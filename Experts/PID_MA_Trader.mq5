//+------------------------------------------------------------------+
//|                                                PID_MA_Trader.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"
#property strict

#include <Trade/Trade.mqh>
#include <CTimeFilter.mqh>

//+------------------------------------------------------------------+
//| EA settings                                                       |
//+------------------------------------------------------------------+
input group "=== EA Settings ==="
//--- Trading parameters
input double InpLots               = 0.01;
input ulong  InpMagic              = 123456;
input int    InpDeviationPoints    = 20;
//--- Signal filtering
input int    InpConfirmationCandles = 2;

//+------------------------------------------------------------------+
//| Indicator parameters                                             |
//+------------------------------------------------------------------+
input group "=== Indicator parameters ==="
//--- Indicator parameters
input int    InpP                  = 2;
input int    InpI                  = 1;
input int    InpD                  = 0;
input double InpMaxIntegral        = 10000.0;

//+------------------------------------------------------------------+
//| Time filter settings                                              |
//+------------------------------------------------------------------+
input group "=== Time Filter ==="
input int InpTradingStartHour        = 0;
input int InpTradingStartMinute      = 0;
input int InpTradingDurationMinutes  = 1440;

input int InpBlockedStartHour1       = 0;
input int InpBlockedStartMinute1     = 0;
input int InpBlockedDurationMinutes1 = 0;

input int InpBlockedStartHour2       = 0;
input int InpBlockedStartMinute2     = 0;
input int InpBlockedDurationMinutes2 = 0;
CTimeFilter g_timeFilter;


//--- Trading objects
CTrade Trade;

//--- Indicator handle
int MAHandle = INVALID_HANDLE;

//--- Last processed candle
datetime LastBarTime = 0;

//+------------------------------------------------------------------+
//| Calculate representative candle price                           |
//+------------------------------------------------------------------+
double GetCandlePrice(const MqlRates &candle)
{
   if(candle.close > candle.open)
      return (candle.close + candle.high) / 2.0;

   if(candle.close < candle.open)
      return (candle.close + candle.low) / 2.0;

   return candle.close;
}


//+------------------------------------------------------------------+
//| Get confirmed trading signal                                     |
//|  1 = BUY                                                         |
//| -1 = SELL                                                        |
//|  0 = No signal                                                   |
//+------------------------------------------------------------------+
bool GetSignal(int &signal)
{
   signal = 0;

   int confirmation = MathMax(1, InpConfirmationCandles);

   if(BarsCalculated(MAHandle) < confirmation + 1)
      return false;

   int direction = 0;

   //--- Check the last N closed M1 candles
   for(int shift = 1; shift <= confirmation; shift++)
   {
      MqlRates candle[1];
      double ma[1];

      if(CopyRates(
         _Symbol,
         PERIOD_M1,
         shift,
         1,
         candle
      ) != 1)
         return false;

      if(CopyBuffer(
         MAHandle,
         0,
         shift,
         1,
         ma
      ) != 1)
         return false;

      double price = GetCandlePrice(candle[0]);

      int current_direction = 0;

      if(price > ma[0])
         current_direction = 1;
      else if(price < ma[0])
         current_direction = -1;

      //--- Equal to MA or conflicting directions
      if(current_direction == 0)
         return true;

      if(direction == 0)
         direction = current_direction;
      else if(direction != current_direction)
         return true;
   }

   signal = direction;

   return true;
}


//+------------------------------------------------------------------+
//| Count EA positions and get their direction                       |
//+------------------------------------------------------------------+
int CountPositions(ENUM_POSITION_TYPE &position_type)
{
   int count = 0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);

      if(ticket == 0)
         continue;

      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      position_type = (ENUM_POSITION_TYPE)
                      PositionGetInteger(POSITION_TYPE);

      count++;
   }

   return count;
}


//+------------------------------------------------------------------+
//| Close all positions belonging to this EA                         |
//+------------------------------------------------------------------+
bool ClosePositions()
{
   bool success = true;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);

      if(ticket == 0)
         continue;

      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;

      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      if(!Trade.PositionClose(ticket))
      {
         Print(
            "Position close failed: ",
            ticket,
            " | ",
            Trade.ResultRetcodeDescription()
         );

         success = false;
      }
   }

   return success;
}


//+------------------------------------------------------------------+
//| Open BUY or SELL                                                 |
//+------------------------------------------------------------------+
void OpenPosition(const int signal)
{
   if(!g_timeFilter.IsAllowed())
   return;
   bool result = false;

   if(signal == 1)
   {
      result = Trade.Buy(
         InpLots,
         _Symbol,
         0.0,
         0.0,
         0.0,
         "PID MA BUY"
      );
   }
   else if(signal == -1)
   {
      result = Trade.Sell(
         InpLots,
         _Symbol,
         0.0,
         0.0,
         0.0,
         "PID MA SELL"
      );
   }

   if(!result)
   {
      Print(
         "Order failed: ",
         Trade.ResultRetcodeDescription()
      );
   }
}


//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpLots <= 0.0 || InpConfirmationCandles < 1)
      return INIT_PARAMETERS_INCORRECT;

   Trade.SetExpertMagicNumber(InpMagic);
   Trade.SetDeviationInPoints(InpDeviationPoints);
   Trade.SetTypeFillingBySymbol(_Symbol);

   //--- Load PID Moving Average on M1
   MAHandle = iCustom(
      _Symbol,
      PERIOD_M1,
      "PID_MovingAverage",
      InpP,
      InpI,
      InpD,
      InpMaxIntegral
   );

   if(MAHandle == INVALID_HANDLE)
   {
      Print(
         "Failed to load PID_MovingAverage. Error: ",
         GetLastError()
      );

      return INIT_FAILED;
   }
   
   g_timeFilter.Configure(
      InpTradingStartHour,
      InpTradingStartMinute,
      InpTradingDurationMinutes,
      InpBlockedStartHour1,
      InpBlockedStartMinute1,
      InpBlockedDurationMinutes1,
      InpBlockedStartHour2,
      InpBlockedStartMinute2,
      InpBlockedDurationMinutes2
   );
   
   Print("PID MA Trader initialized.");

   return INIT_SUCCEEDED;
}


//+------------------------------------------------------------------+
//| Deinitialization                                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(MAHandle != INVALID_HANDLE)
      IndicatorRelease(MAHandle);
}


//+------------------------------------------------------------------+
//| Main tick                                                        |
//+------------------------------------------------------------------+
void OnTick()
{
   datetime current_bar_time = iTime(
      _Symbol,
      PERIOD_M1,
      0
   );

   if(current_bar_time == 0)
      return;

   //--- Process only once per new M1 candle
   if(current_bar_time == LastBarTime)
      return;

   int signal = 0;

   //--- Wait until indicator data is available
   if(!GetSignal(signal))
      return;

   LastBarTime = current_bar_time;

   //--- No confirmed direction
   if(signal == 0)
      return;

   //--- Check existing positions
   ENUM_POSITION_TYPE current_type = POSITION_TYPE_BUY;

   int position_count = CountPositions(current_type);

   //--- Already have a position in the desired direction
   if(position_count == 1)
   {
      if(
         (signal == 1 && current_type == POSITION_TYPE_BUY) ||
         (signal == -1 && current_type == POSITION_TYPE_SELL)
      )
      {
         return;
      }
   }

   //--- Close existing positions before reversing
   if(position_count > 0)
   {
      if(!ClosePositions())
         return;

      //--- Verify that all positions are closed
      ENUM_POSITION_TYPE check_type = POSITION_TYPE_BUY;

      if(CountPositions(check_type) > 0)
         return;
   }

   //--- Open new position
   OpenPosition(signal);
}
