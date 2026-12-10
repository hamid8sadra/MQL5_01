//+------------------------------------------------------------------+
//|                                   Ind_DynamicRangeWeightedMA.mq5 |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input int    InpPeriod1                = 15;
input double InpPriceRangeWeightPower1 = 2.0;
input double InpCandleLocation1 = 0.0;
input int    InpPeriod2                = 30;
input double InpPriceRangeWeightPower2 = 2.0;
input double InpCandleLocation2 = 0.0;

string indicator_name = "Ind_DynamicRangeWeightedMA";
int handle1 = 0;
int handle2 = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
//---
   handle1 = iCustom(_Symbol,PERIOD_CURRENT,indicator_name,InpPeriod1,InpPriceRangeWeightPower1,10,InpCandleLocation1,1,STYLE_SOLID);
   handle2 = iCustom(_Symbol,PERIOD_CURRENT,indicator_name,InpPeriod2,InpPriceRangeWeightPower2,10,InpCandleLocation2,2,STYLE_SOLID);
//---
   return(INIT_SUCCEEDED);
  }
//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
//---
   
  }
//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
  {
//---
   
  }
//+------------------------------------------------------------------+
