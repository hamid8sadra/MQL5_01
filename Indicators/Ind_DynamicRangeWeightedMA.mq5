//+------------------------------------------------------------------+
//|                                   Ind_DynamicRangeWeightedMA.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window

#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   1

#property indicator_label1  "Dynamic Range Weighted MA"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrDodgerBlue, clrOrange
//#property indicator_width1  2

//---------------------------------------------------------#include "DynamicPeriod.mqh" START
#ifndef C_DYNAMIC_PERIOD_MQH
#define C_DYNAMIC_PERIOD_MQH

class CDynamicPeriod
{
private:
   string m_symbol;

   int    m_target_period;
   int    m_day_period;
   double m_current_location;

   // Expected tick volume for each minute of the day.
   double m_volume_profile[1440];

   // Global average and required volume.
   double m_average_volume_per_minute;
   double m_required_volume;

   bool m_global_initialized;

   // Time tracking.
   datetime m_current_bar_time;
   datetime m_last_processed_minute;

   int m_effective_period;

   // ---------------------------------------------------------
   // Get minute of day: 0 ... 1439
   // ---------------------------------------------------------
   int GetMinuteOfDay(datetime time)
   {
      MqlDateTime dt;
      TimeToStruct(time, dt);

      return dt.hour * 60 + dt.min;
   }

   // ---------------------------------------------------------
   // Update one minute-of-day profile entry.
   // ---------------------------------------------------------
   void UpdateProfile(int minute, double volume)
   {
      double alpha = 1.0 / m_day_period;

      m_volume_profile[minute] =
         m_volume_profile[minute] * (1.0 - alpha)
         + volume * alpha;
   }

   // ---------------------------------------------------------
   // Update global average.
   // Only actual candles are processed.
   // ---------------------------------------------------------
   void UpdateGlobalAverage(double volume)
   {
      if(!m_global_initialized)
      {
         m_average_volume_per_minute = volume;
         m_global_initialized = true;
      }
      else
      {
         double alpha =
            1.0 / ((double)m_day_period * 1440.0);

         m_average_volume_per_minute =
            m_average_volume_per_minute * (1.0 - alpha)
            + volume * alpha;
      }

      m_required_volume =
         m_average_volume_per_minute * m_target_period;
   }

   // ---------------------------------------------------------
   // Process one elapsed clock minute.
   // ---------------------------------------------------------
   void ProcessMinute(
      datetime minute_time,
      bool candle_exists,
      double volume
   )
   {
      int minute = GetMinuteOfDay(minute_time);

      // Profile always updates.
      // Missing candle = zero volume.
      UpdateProfile(
         minute,
         candle_exists ? volume : 0.0
      );

      // Global average only updates with actual candles.
      if(candle_exists)
         UpdateGlobalAverage(volume);
   }

   // ---------------------------------------------------------
   // Initialize historical averages.
   //
   // 1. Retrieve last day_period completed D1 candles.
   // 2. Retrieve M1 candles separately for each D1 interval.
   // 3. Inspect every M1 candle.
   // ---------------------------------------------------------
   void InitializeHistory(datetime current_d1_open)
   {
      double profile_sums[1440];

      ArrayInitialize(profile_sums, 0.0);
      ArrayInitialize(m_volume_profile, 0.0);

      double global_volume_sum = 0.0;
      long global_candle_count = 0;

      // Retrieve completed D1 candles.
      MqlRates daily_rates[];

      ArraySetAsSeries(daily_rates, false);

      int daily_count = CopyRates(
         m_symbol,
         PERIOD_D1,
         1,
         m_day_period,
         daily_rates
      );

      if(daily_count < 0)
         daily_count = 0;

      // Process each available historical day.
      for(int d = 0; d < daily_count; d++)
      {
         datetime day_start = daily_rates[d].time;

         // End boundary is the next D1 candle's opening time.
         datetime day_end;

         if(d + 1 < daily_count)
         {
            day_end = daily_rates[d + 1].time;
         }
         else
         {
            // Most recent completed D1 candle ends
            // when the current D1 candle begins.
            day_end = current_d1_open;
         }

         if(day_end <= day_start)
            continue;

         MqlRates minute_rates[];

         ArraySetAsSeries(minute_rates, false);

         int minute_count = CopyRates(
            m_symbol,
            PERIOD_M1,
            day_start,
            day_end - 1,
            minute_rates
         );

         if(minute_count <= 0)
            continue;

         // Inspect every retrieved M1 candle.
         for(int i = 0; i < minute_count; i++)
         {
            datetime candle_time = minute_rates[i].time;

            // Verify candle belongs to this D1 interval.
            if(candle_time < day_start ||
               candle_time >= day_end)
               continue;

            int minute = GetMinuteOfDay(candle_time);

            double volume =
               (double)minute_rates[i].tick_volume;

            // Daily profile initialization.
            profile_sums[minute] += volume;

            // Global average initialization.
            global_volume_sum += volume;
            global_candle_count++;
         }
      }

      // Initialize profile using SMA.
      // Missing days and missing minutes contribute zero.
      // Always divide by requested day_period.
      for(int minute = 0; minute < 1440; minute++)
      {
         m_volume_profile[minute] =
            profile_sums[minute] / m_day_period;
      }

      // Initialize global average using actual candles only.
      if(global_candle_count > 0)
      {
         m_average_volume_per_minute =
            global_volume_sum / global_candle_count;

         m_global_initialized = true;
      }
      else
      {
         m_average_volume_per_minute = 0.0;
         m_global_initialized = false;
      }

      m_required_volume =
         m_average_volume_per_minute * m_target_period;
   }

   // ---------------------------------------------------------
   // Process all elapsed clock minutes.
   //
   // Missing M1 candles update profile with zero.
   // Actual M1 candles update both averages.
   //
   // Returns false if MT5 history retrieval fails.
   // ---------------------------------------------------------
   bool ProcessElapsedMinutes(datetime last_completed)
   {
      datetime first_unprocessed =
         m_last_processed_minute + 60;

      if(first_unprocessed > last_completed)
         return true;

      MqlRates rates[];

      ArraySetAsSeries(rates, false);

      int copied = CopyRates(
         m_symbol,
         PERIOD_M1,
         first_unprocessed,
         last_completed,
         rates
      );

      if(copied < 0)
         return false;

      int rate_index = 0;

      // Process every elapsed clock minute.
      for(datetime minute_time = first_unprocessed;
          minute_time <= last_completed;
          minute_time += 60)
      {
         // Skip older rates, if any.
         while(rate_index < copied &&
               rates[rate_index].time < minute_time)
         {
            rate_index++;
         }

         bool candle_exists = false;
         double volume = 0.0;

         if(rate_index < copied &&
            rates[rate_index].time == minute_time)
         {
            candle_exists = true;

            volume = (double)rates[rate_index].tick_volume;

            rate_index++;
         }

         ProcessMinute(
            minute_time,
            candle_exists,
            volume
         );

         m_last_processed_minute = minute_time;
      }

      return true;
   }

   // ---------------------------------------------------------
   // Calculate effective period.
   //
   // Current candle is always included.
   // +100 = backward only.
   // -100 = forward only.
   //   0 = approximately centered.
   // ---------------------------------------------------------
   int CalculateEffectivePeriod()
   {
      if(m_required_volume <= 0.0)
         return m_target_period;

      datetime current_time =
         iTime(m_symbol, PERIOD_M1, 0);

      if(current_time <= 0)
         return m_target_period;

      int current_minute = GetMinuteOfDay(current_time);

      double accumulated_volume =
         m_volume_profile[current_minute];

      if(accumulated_volume >= m_required_volume)
         return 1;

      double backward_ratio =
         (m_current_location + 100.0) / 200.0;

      int previous_backward = 0;
      int previous_forward = 0;

      for(int length = 2; length <= 1440; length++)
      {
         int backward = (int)MathRound(
            (length - 1) * backward_ratio
         );

         int forward = length - 1 - backward;

         // Add newly included backward candle.
         if(backward > previous_backward)
         {
            int minute =
               (current_minute - backward + 1440) % 1440;

            accumulated_volume += m_volume_profile[minute];
         }

         // Add newly included forward candle.
         if(forward > previous_forward)
         {
            int minute =
               (current_minute + forward) % 1440;

            accumulated_volume += m_volume_profile[minute];
         }

         if(accumulated_volume >= m_required_volume)
            return length;

         previous_backward = backward;
         previous_forward = forward;
      }

      return 1440;
   }

public:

   // ---------------------------------------------------------
   // Constructor
   // ---------------------------------------------------------
   CDynamicPeriod()
   {
      m_symbol = "";

      m_target_period = 15;
      m_day_period = 10;
      m_current_location = 0.0;

      m_average_volume_per_minute = 0.0;
      m_required_volume = 0.0;

      m_global_initialized = false;

      m_current_bar_time = 0;
      m_last_processed_minute = 0;

      m_effective_period = 15;

      ArrayInitialize(m_volume_profile, 0.0);
   }

   // ---------------------------------------------------------
   // Initialize
   // ---------------------------------------------------------
   bool Init(
      string symbol = "",
      int target_period = 15,
      int day_period = 10,
      double current_candle_location_in_window = 0.0
   )
   {
      m_symbol = (symbol == "") ? _Symbol : symbol;

      m_target_period = MathMax(1, target_period);
      m_day_period = MathMax(1, day_period);

      m_current_location = MathMax(
         -100.0,
         MathMin(100.0, current_candle_location_in_window)
      );

      m_average_volume_per_minute = 0.0;
      m_required_volume = 0.0;

      m_global_initialized = false;

      m_current_bar_time = 0;
      m_last_processed_minute = 0;

      m_effective_period = m_target_period;

      ArrayInitialize(m_volume_profile, 0.0);

      datetime current_bar =
         iTime(m_symbol, PERIOD_M1, 0);

      datetime current_d1_open =
         iTime(m_symbol, PERIOD_D1, 0);

      if(current_bar <= 0 || current_d1_open <= 0)
         return false;

      // Initialize from completed D1 candles and their M1 data.
      InitializeHistory(current_d1_open);

      // The historical initialization ends before the
      // current D1 session. Process its elapsed M1 minutes
      // using live EMA updates.
      m_last_processed_minute =
         current_d1_open - 60;

      if(!ProcessElapsedMinutes(current_bar - 60))
      {
         // Keep the unprocessed time so Update() can retry.
      }

      m_current_bar_time = current_bar;

      m_effective_period = CalculateEffectivePeriod();

      return true;
   }

   // ---------------------------------------------------------
   // Update
   // Call from OnTick().
   // ---------------------------------------------------------
   void Update()
   {
      datetime current_bar =
         iTime(m_symbol, PERIOD_M1, 0);

      if(current_bar <= 0)
         return;

      datetime previous_bar_time = m_current_bar_time;
      datetime previous_processed = m_last_processed_minute;

      // Process any elapsed minutes, even if history
      // retrieval failed during an earlier attempt.
      if(!ProcessElapsedMinutes(current_bar - 60))
         return;

      m_current_bar_time = current_bar;

      // Recalculate only when a new bar appears or
      // previously unavailable history was processed.
      if(current_bar != previous_bar_time ||
         m_last_processed_minute != previous_processed)
      {
         m_effective_period = CalculateEffectivePeriod();
      }
   }

   // ---------------------------------------------------------
   // Getters
   // ---------------------------------------------------------
   int GetEffectivePeriod()
   {
      return m_effective_period;
   }

   double GetAverageTickVolumePerMinute()
   {
      return m_average_volume_per_minute;
   }

   double GetRequiredTickVolume()
   {
      return m_required_volume;
   }
};

#endif
//---------------------------------------------------------#include "DynamicPeriod.mqh" END

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input int    InpPeriod                = 15;
input double InpPriceRangeWeightPower = 2.0;
input int InpDayPeriod = 10;
input double InpCandleLocation = 0.0;
input int InpLineWidth = 2;
input ENUM_LINE_STYLE InpLineStyle = STYLE_SOLID;
//+------------------------------------------------------------------+
//| Buffers                                                          |
//+------------------------------------------------------------------+
double MovingAverageBuffer[];
double ColorIndexBuffer[];

//+------------------------------------------------------------------+
//| Global variables                                                 |
//+------------------------------------------------------------------+
CDynamicPeriod DynamicPeriod;

datetime LastCalculatedBar = 0;
int LastEffectivePeriod = 0;

//+------------------------------------------------------------------+
//| Calculate one indicator value                                    |
//+------------------------------------------------------------------+
double CalculateMovingAverage(
   const int index,
   const int period,
   const int rates_total,
   const double &high[],
   const double &low[],
   const double &close[]
)
{
   if(index + period > rates_total)
      return EMPTY_VALUE;

   double max_range = 0.0;

   for(int i = index; i < index + period; i++)
   {
      double candle_range = high[i] - low[i];

      if(candle_range > max_range)
         max_range = candle_range;
   }

   double weighted_price_sum = 0.0;
   double weight_sum = 0.0;

   for(int i = index; i < index + period; i++)
   {
      double reference_average;

      // Use the already calculated preceding candle.
      if(i + 1 < rates_total &&
         MovingAverageBuffer[i + 1] != EMPTY_VALUE)
      {
         reference_average = MovingAverageBuffer[i + 1];
      }
      else if(i + 1 < rates_total)
      {
         reference_average = close[i + 1];
      }
      else
      {
         reference_average = close[i];
      }

      double high_distance =
         MathAbs(high[i] - reference_average);

      double low_distance =
         MathAbs(low[i] - reference_average);

      double selected_price =
         (high_distance > low_distance)
         ? high[i]
         : low[i];

      double candle_range = high[i] - low[i];

      double weight;

      if(max_range > 0.0)
      {
         weight = MathPow(
            candle_range / max_range,
            InpPriceRangeWeightPower
         );
      }
      else
      {
         weight = 1.0;
      }

      weighted_price_sum += selected_price * weight;
      weight_sum += weight;
   }

   if(weight_sum <= 0.0)
      return EMPTY_VALUE;

   return weighted_price_sum / weight_sum;
}

//+------------------------------------------------------------------+
//| Initialize historical values                                     |
//+------------------------------------------------------------------+
void InitializeHistoricalValues(
   const int rates_total,
   const int effective_period,
   const double &high[],
   const double &low[],
   const double &close[]
)
{
   // Calculate from oldest to newest.
   for(int i = rates_total - 1; i >= 0; i--)
   {
      MovingAverageBuffer[i] = CalculateMovingAverage(
         i,
         effective_period,
         rates_total,
         high,
         low,
         close
      );

      ColorIndexBuffer[i] =
         (i < effective_period) ? 1.0 : 0.0;
   }
}

//+------------------------------------------------------------------+
//| Update recent candle colors                                      |
//+------------------------------------------------------------------+

void UpdateColors(
   const int rates_total,
   const int effective_period
)
{
   int update_count = MathMin(
      rates_total,
      effective_period * 3
   );

   // Reset recent candles to blue.
   for(int i = 0; i < update_count; i++)
      ColorIndexBuffer[i] = 0.0;

   // Paint the effective-period window orange.
   int orange_count = MathMin(
      rates_total,
      effective_period
   );

   for(int i = 0; i < orange_count; i++)
      ColorIndexBuffer[i] = 1.0;
}

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   if(_Period != PERIOD_M1)
   {
      Print("This indicator requires an M1 chart.");
      return INIT_FAILED;
   }

   if(InpPeriod < 1 || InpPriceRangeWeightPower < 0.0)
   {
      Print("Invalid indicator inputs.");
      return INIT_PARAMETERS_INCORRECT;
   }

   SetIndexBuffer(
      0,
      MovingAverageBuffer,
      INDICATOR_DATA
   );

   SetIndexBuffer(
      1,
      ColorIndexBuffer,
      INDICATOR_COLOR_INDEX
   );

   ArraySetAsSeries(MovingAverageBuffer, true);
   ArraySetAsSeries(ColorIndexBuffer, true);

   PlotIndexSetDouble(
      0,
      PLOT_EMPTY_VALUE,
      EMPTY_VALUE
   );
   
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH, InpLineWidth);
   PlotIndexSetInteger(0, PLOT_LINE_STYLE, InpLineStyle);
   
   IndicatorSetString(
      INDICATOR_SHORTNAME,
      "Dynamic Range Weighted MA (" +
      IntegerToString(InpPeriod) + ")"
   );

   if(!DynamicPeriod.Init(
      _Symbol,
      InpPeriod,
      InpDayPeriod,
      InpCandleLocation
   ))
   {
      Print("DynamicPeriod initialization failed.");
      return INIT_FAILED;
   }

   LastCalculatedBar = 0;
   LastEffectivePeriod = 0;

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Main calculation                                                 |
//+------------------------------------------------------------------+
int OnCalculate(
   const int rates_total,
   const int prev_calculated,
   const datetime &time[],
   const double &open[],
   const double &high[],
   const double &low[],
   const double &close[],
   const long &tick_volume[],
   const long &volume[],
   const int &spread[]
)
{
   if(rates_total < 2)
      return 0;

   ArraySetAsSeries(time, true);
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   ArraySetAsSeries(close, true);

   // Update dynamic period.
   DynamicPeriod.Update();

   int effective_period =
      DynamicPeriod.GetEffectivePeriod();

   if(effective_period < 1)
      return prev_calculated;

   bool new_bar =
      (time[0] != LastCalculatedBar);

   // First initialization or terminal history reset.
   if(prev_calculated == 0)
   {
      InitializeHistoricalValues(
         rates_total,
         effective_period,
         high,
         low,
         close
      );

      LastCalculatedBar = time[0];
      LastEffectivePeriod = effective_period;

      return rates_total;
   }

   // Update only the current open candle.
   // Its High and Low change on every tick.
   MovingAverageBuffer[0] = CalculateMovingAverage(
      0,
      effective_period,
      rates_total,
      high,
      low,
      close
   );

   // Update colors when a new candle appears
   // or the effective period changes.
   if(new_bar ||
      effective_period != LastEffectivePeriod)
   {
      UpdateColors(
         rates_total,
         effective_period
      );

      LastCalculatedBar = time[0];
      LastEffectivePeriod = effective_period;
   }

   return rates_total;
}
//+------------------------------------------------------------------+
