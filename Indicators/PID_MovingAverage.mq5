//+------------------------------------------------------------------+
//|                                            PID_MovingAverage.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window



#property copyright "PID Moving Average"
#property version   "1.20"
#property strict

#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1

#property indicator_label1  "PID MA"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_width1  2

//========================================================================== PIDMovingAverage.mqh START

#ifndef PID_MOVING_AVERAGE_MQH
#define PID_MOVING_AVERAGE_MQH

class CPIDMovingAverage
{
private:
   double m_kp;
   double m_ki;
   double m_kd;

   double m_integral;
   double m_previous_error;
   double m_output;

   double m_max_integral;
   bool   m_initialized;

   // Calculate representative candle price
   double GetCandlePrice(
      const double open,
      const double high,
      const double low,
      const double close
   )
   {
      if(close > open)
         return (close + high) / 2.0;

      if(close < open)
         return (close + low) / 2.0;

      return close;
   }

public:

   CPIDMovingAverage()
   {
      m_kp = 0.2;
      m_ki = 0.001;
      m_kd = 0.1;

      m_max_integral = 10000.0;

      Reset();
   }

   // Configure PID coefficients
   void Configure(
      const double kp,
      const double ki,
      const double kd,
      const double max_integral = 10000.0
   )
   {
      m_kp = MathMax(0.0, kp);
      m_ki = MathMax(0.0, ki);
      m_kd = MathMax(0.0, kd);

      m_max_integral = MathMax(0.0, max_integral);

      Reset();
   }

   // Change coefficients without resetting PID state
   void SetGains(
      const double kp,
      const double ki,
      const double kd
   )
   {
      m_kp = MathMax(0.0, kp);
      m_ki = MathMax(0.0, ki);
      m_kd = MathMax(0.0, kd);
   }

   // Reset internal state
   void Reset()
   {
      m_integral       = 0.0;
      m_previous_error = 0.0;
      m_output         = 0.0;
      m_initialized    = false;
   }

   // Calculate using a completed candle
   double Calculate(
      const double open,
      const double high,
      const double low,
      const double close
   )
   {
      double price = GetCandlePrice(
         open,
         high,
         low,
         close
      );

      if(!m_initialized)
      {
         m_output         = price;
         m_integral       = 0.0;
         m_previous_error = 0.0;
         m_initialized    = true;

         return m_output;
      }

      double error = price - m_output;

      // P
      double p = m_kp * error;

      // I
      m_integral += error;

      if(m_max_integral > 0.0)
      {
         m_integral = MathMax(
            -m_max_integral,
            MathMin(m_integral, m_max_integral)
         );
      }

      double i = m_ki * m_integral;

      // D
      double d = m_kd * (error - m_previous_error);

      // Update output
      m_output += p + i + d;

      m_previous_error = error;

      return m_output;
   }

   double GetValue() const
   {
      return m_output;
   }
};

#endif

//========================================================================== PIDMovingAverage.mqh END

//--- Initial parameters
input int InpP = 1; // Proportional
input int InpI = 0; // Integral
input int InpD = 0; // Derivative

input double InpMaxIntegral = 10000.0;

//--- Indicator buffer
double PIDBuffer[];

//--- PID instance
CPIDMovingAverage PID;

//--- Runtime parameters
int CurrentP;
int CurrentI;
int CurrentD;

//--- Last processed M1 candle
datetime LastProcessedTime = 0;

//--- Keyboard state
bool NPressed = false;


//+------------------------------------------------------------------+
//| Update PID gains and chart comment                               |
//+------------------------------------------------------------------+
void UpdatePID()
{
   PID.SetGains(
      CurrentP * 0.001,
      CurrentI * 0.00001,
      CurrentD * 0.001
   );

   Comment(
      "PID Moving Average (M1)\n",
      "-----------------------------\n",
      "P : ", CurrentP,
      "   (", DoubleToString(CurrentP * 0.1, 3), ")\n",
      "I : ", CurrentI,
      "   (", DoubleToString(CurrentI * 0.001, 5), ")\n",
      "D : ", CurrentD,
      "   (", DoubleToString(CurrentD * 0.1, 3), ")\n",
      "-----------------------------\n",
      "P / N+P : Proportional\n",
      "I / N+I : Integral\n",
      "D / N+D : Derivative\n",
      "Hold N to decrease"
   );
}


//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Require M1 chart
   if(_Period != PERIOD_M1)
   {
      Print("PID Moving Average requires M1 timeframe.");
      return INIT_FAILED;
   }

   //--- Indicator buffer
   SetIndexBuffer(0, PIDBuffer, INDICATOR_DATA);
   ArraySetAsSeries(PIDBuffer, true);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   //--- Initialize runtime parameters
   CurrentP = (int)MathMax(0, InpP);
   CurrentI = (int)MathMax(0, InpI);
   CurrentD = (int)MathMax(0, InpD);

   //--- Initialize PID
   PID.Configure(
      CurrentP * 0.1,
      CurrentI * 0.001,
      CurrentD * 0.1,
      InpMaxIntegral
   );

   IndicatorSetString(
      INDICATOR_SHORTNAME,
      "PID Moving Average (M1)"
   );

   UpdatePID();

   return INIT_SUCCEEDED;
}


//+------------------------------------------------------------------+
//| Keyboard events                                                  |
//+------------------------------------------------------------------+
void OnChartEvent(
   const int id,
   const long &lparam,
   const double &dparam,
   const string &sparam
)
{
   int key = (int)lparam;

   //--- N pressed
   if(id == CHARTEVENT_KEYDOWN && key == 'N')
   {
      NPressed = true;
      UpdatePID();
      return;
   }

   //--- N released
   if(id == CHARTEVENT_KEYUP && key == 'N')
   {
      NPressed = false;
      UpdatePID();
      return;
   }

   if(id != CHARTEVENT_KEYDOWN)
      return;

   //--- Ignore keyboard auto-repeat
   ushort key_state = (ushort)StringToInteger(sparam);

   if((key_state & 0x4000) != 0)
      return;

   int change = NPressed ? -1 : 1;

   bool changed = true;

   switch(key)
   {
      case 'P':
         CurrentP = (int)MathMax(0, CurrentP + change);
         break;

      case 'I':
         CurrentI = (int)MathMax(0, CurrentI + change);
         break;

      case 'D':
         CurrentD = (int)MathMax(0, CurrentD + change);
         break;

      default:
         changed = false;
         break;
   }

   if(changed)
      UpdatePID();
}


//+------------------------------------------------------------------+
//| Deinitialization                                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   Comment("");
}


//+------------------------------------------------------------------+
//| Calculation                                                      |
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

   //--- Series indexing
   ArraySetAsSeries(time, true);
   ArraySetAsSeries(open, true);
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   ArraySetAsSeries(close, true);

   //===============================================================
   // Initial calculation / history reload
   //===============================================================
   if(prev_calculated == 0 || LastProcessedTime == 0)
   {
      PID.Reset();

      // Oldest to newest, excluding current candle
      for(int i = rates_total - 1; i >= 1; i--)
      {
         PIDBuffer[i] = PID.Calculate(
            open[i],
            high[i],
            low[i],
            close[i]
         );
      }

      LastProcessedTime = time[1];

      // Current candle holds previous output
      PIDBuffer[0] = PID.GetValue();

      return rates_total;
   }

   //===============================================================
   // Find last processed candle
   //===============================================================
   int last_shift = iBarShift(
      _Symbol,
      PERIOD_M1,
      LastProcessedTime,
      true
   );

   //===============================================================
   // History changed / previous candle unavailable
   //===============================================================
   if(last_shift < 0)
   {
      PID.Reset();

      for(int i = rates_total - 1; i >= 1; i--)
      {
         PIDBuffer[i] = PID.Calculate(
            open[i],
            high[i],
            low[i],
            close[i]
         );
      }

      LastProcessedTime = time[1];
   }

   //===============================================================
   // Process newly closed candles
   //===============================================================
   else if(last_shift >= 2)
   {
      // Process chronologically
      for(int i = last_shift - 1; i >= 1; i--)
      {
         PIDBuffer[i] = PID.Calculate(
            open[i],
            high[i],
            low[i],
            close[i]
         );
      }

      LastProcessedTime = time[1];
   }

   //===============================================================
   // Hold output during current candle
   //===============================================================
   PIDBuffer[0] = PID.GetValue();

   return rates_total;
}
