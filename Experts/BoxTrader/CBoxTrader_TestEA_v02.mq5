
//+------------------------------------------------------------------+
//| CBoxTrader_TestEA.mq5                                            |
//| Minimal Visual Strategy Tester for CBoxTrader                   |
//+------------------------------------------------------------------+
#property strict
#property version "1.00"

#include <CBoxTrader_v02.mqh>

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+

input group "=== CBoxTrader Configuration ==="

 int    InpMagicNumber       = 1234;
 string InpComment           = "";

input group "=== Drawing Settings ==="

 int    InpBoxLevelsLength   = 50;
 int    InpBoxLevelsWidth    = 1;
 int    InpBoxBorderWidth    = 1;
 int    InpBoxFontSize       = 8;
 bool   InpDrawLines         = true;

input group "=== Trading Settings ==="

 string InpSymbol          = "";       // Empty = chart symbol
input double InpLot        = 0.05;
input double InpLotSlope   = 1.0;
 string InpNote            = "";
 string InpFiltersNames    = "";
 string InpFiltersValues   = "";

enum ENUM_BOX_PLACEMENT
{
   BOX_EXPLICIT_PRICES = 0,
   BOX_RELATIVE_TO_MARKET = 1
};

ENUM_BOX_PLACEMENT InpPlacement = BOX_RELATIVE_TO_MARKET;

 double InpBuyStartPrice     = 0.0;
 double InpSellStartPrice    = 0.0;

input int    InpFirstStartPoints  = 100;
input int    InpDistancePoints    = 200;
input double InpPositionsDistanceSlope = 1.0;
input int    InpNumberOfPositions = 5;


//+------------------------------------------------------------------+
//| Constants                                                        |
//+------------------------------------------------------------------+

#define BUTTON_NAME "CBT_TEST_PLACE_CLOSE"

//+------------------------------------------------------------------+
//| Global objects and state                                         |
//+------------------------------------------------------------------+

CBoxTrader g_box_trader;

string g_symbol = "";

string g_last_operation = "Not started";

datetime g_last_operation_time = 0;

//--- Space-key debounce (prevents keyboard auto-repeat from toggling repeatedly)
ulong g_last_space_press_ms = 0;

int handler_1_volume = 0;
int handler_2_BB = 0;

//+------------------------------------------------------------------+
//| Count positions and pending orders belonging to this magic      |
//+------------------------------------------------------------------+

void GetTradeCounts(int &position_count,
                    int &order_count)
{
   position_count = 0;
   order_count = 0;

   //--- Positions

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);

      if(ticket == 0)
         continue;

      if((int)PositionGetInteger(POSITION_MAGIC)
         != InpMagicNumber)
         continue;

      position_count++;
   }

   //--- Pending orders

   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);

      if(ticket == 0)
         continue;

      if((int)OrderGetInteger(ORDER_MAGIC)
         != InpMagicNumber)
         continue;

      order_count++;
   }
}

//+------------------------------------------------------------------+
//| Check whether any trades belonging to this magic exist           |
//+------------------------------------------------------------------+

bool HasActiveTrades()
{
   int positions = 0;
   int orders = 0;

   GetTradeCounts(positions, orders);

   return (positions > 0 || orders > 0);
}

//+------------------------------------------------------------------+
//| Create native chart button                                       |
//+------------------------------------------------------------------+

bool CreateButton()
{
   if(ObjectFind(0, BUTTON_NAME) >= 0)
      ObjectDelete(0, BUTTON_NAME);

   if(!ObjectCreate(0, BUTTON_NAME, OBJ_BUTTON, 0, 0, 0))
   {
      Print("TestEA: Cannot create button. Error=", GetLastError());
      return false;
   }

   ObjectSetInteger(0, BUTTON_NAME, OBJPROP_CORNER,
                    CORNER_LEFT_UPPER);

   ObjectSetInteger(0, BUTTON_NAME, OBJPROP_XDISTANCE, 100);
   ObjectSetInteger(0, BUTTON_NAME, OBJPROP_YDISTANCE, 30);

   ObjectSetInteger(0, BUTTON_NAME, OBJPROP_XSIZE, 140);
   ObjectSetInteger(0, BUTTON_NAME, OBJPROP_YSIZE, 40);

   ObjectSetInteger(0, BUTTON_NAME, OBJPROP_FONTSIZE, 12);

   ObjectSetString(0, BUTTON_NAME, OBJPROP_FONT, "Arial");

   ObjectSetInteger(0, BUTTON_NAME, OBJPROP_COLOR, clrWhite);

   ObjectSetInteger(0, BUTTON_NAME, OBJPROP_BGCOLOR,
                    clrForestGreen);

   ObjectSetInteger(0, BUTTON_NAME, OBJPROP_BORDER_COLOR,
                    clrDarkGray);

   ObjectSetInteger(0, BUTTON_NAME, OBJPROP_SELECTABLE, true);
   ObjectSetInteger(0, BUTTON_NAME, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, BUTTON_NAME, OBJPROP_HIDDEN, false);
   ObjectSetInteger(0, BUTTON_NAME, OBJPROP_STATE, false);

   UpdateButton();

   ChartRedraw();

   return true;
}

//+------------------------------------------------------------------+
//| Update button appearance                                         |
//+------------------------------------------------------------------+

void UpdateButton()
{
   if(ObjectFind(0, BUTTON_NAME) < 0)
      return;

   bool active = HasActiveTrades();

   ObjectSetString(
      0,
      BUTTON_NAME,
      OBJPROP_TEXT,
      active ? "CLOSE" : "PLACE"
   );

   ObjectSetInteger(
      0,
      BUTTON_NAME,
      OBJPROP_BGCOLOR,
      active ? clrFireBrick : clrForestGreen
   );

   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Display current state and last operation                         |
//+------------------------------------------------------------------+

void UpdateStatus()
{
   int positions = 0;
   int orders = 0;

   GetTradeCounts(positions, orders);

   bool active = (positions > 0 || orders > 0);

   string state = active ? "ACTIVE" : "INACTIVE";

   string placement =
      (InpPlacement == BOX_EXPLICIT_PRICES)
      ? "Explicit prices"
      : "Relative to market";

   string operation_time = "N/A";

   if(g_last_operation_time > 0)
   {
      operation_time = TimeToString(
         g_last_operation_time,
         TIME_DATE | TIME_SECONDS
      );
   }

   string status = "";

   status += "CBoxTrader Test EA\n";
   status += "------------------------------\n";

   status += "Symbol: " + g_symbol + "\n";
   status += "Magic: " + IntegerToString(InpMagicNumber) + "\n";

   status += "Box state: " + state + "\n";

   status += "Open positions: "
             + IntegerToString(positions) + "\n";

   status += "Pending orders: "
             + IntegerToString(orders) + "\n";

   status += "------------------------------\n";

   status += "Placement: " + placement + "\n";

   status += "Lot: " + DoubleToString(InpLot, 2) + "\n";

   status += "Levels per side: "
             + IntegerToString(InpNumberOfPositions) + "\n";

   status += "Distance: "
             + IntegerToString(InpDistancePoints) + " points\n";

   status += "------------------------------\n";

   status += "Last operation: " + g_last_operation + "\n";

   status += "Operation time: " + operation_time + "\n";

   status += "------------------------------\n";

   status += "Click button or press SPACE to PLACE / CLOSE";

   Comment(status);

   UpdateButton();
}

//+------------------------------------------------------------------+
//| Place a box using actual CBoxTrader methods                      |
//+------------------------------------------------------------------+

bool PlaceBox()
{
   bool result = false;

   if(InpPlacement == BOX_EXPLICIT_PRICES)
   {
      result = g_box_trader.PlantPositions(
         g_symbol,
         InpLot,
         InpFiltersNames,
         InpBuyStartPrice,
         InpSellStartPrice,
         InpDistancePoints,
         InpNumberOfPositions,
         InpFiltersValues,
         InpPositionsDistanceSlope,
         InpLotSlope
      );
   }
   else
   {
      result = g_box_trader.PlantPositions(
         g_symbol,
         InpLot,
         InpFiltersNames,
         InpFirstStartPoints,
         InpDistancePoints,
         InpNumberOfPositions,
         InpFiltersValues,
         InpPositionsDistanceSlope,
         InpLotSlope
      );
   }

   return result;
}

//+------------------------------------------------------------------+
//| Handle button click                                              |
//+------------------------------------------------------------------+

void HandleButtonClick()
{
   if(HasActiveTrades())
   {
      //--- CLOSE

      g_box_trader.CloseAllPositionsAndRemoveOrders();

      g_last_operation = "CLOSE requested";

      Print("TestEA: CLOSE requested.");
   }
   else
   {
      //--- PLACE

      bool result = PlaceBox();

      if(result)
      {
         g_last_operation = "PLACE accepted";

         Print("TestEA: PLACE accepted.");
      }
      else
      {
         g_last_operation = "PLACE failed";

         Print("TestEA: PLACE failed.");
      }
   }

   g_last_operation_time = TimeCurrent();

   UpdateStatus();
}

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+

int OnInit()
{
   //handler_1_volume = iVolumes(_Symbol,PERIOD_CURRENT,VOLUME_TICK);
   //handler_2_BB = iBands(_Symbol,PERIOD_CURRENT,60,0,2,PRICE_CLOSE);
   //--- Resolve symbol

   g_symbol = (InpSymbol == "") ? _Symbol : InpSymbol;

   if(!SymbolSelect(g_symbol, true))
   {
      Print("TestEA: Cannot select symbol ", g_symbol);

      return INIT_FAILED;
   }

   //--- Initialize CBoxTrader

   g_box_trader.OnCreate(
      InpMagicNumber,
      InpComment,
      InpBoxLevelsLength,
      InpBoxLevelsWidth,
      InpBoxBorderWidth,
      InpBoxFontSize,
      InpDrawLines
   );

   //--- Create button

   if(!CreateButton())
      return INIT_FAILED;

   g_last_operation = "Initialized";

   g_last_operation_time = TimeCurrent();

   UpdateStatus();

   Print("CBoxTrader Test EA initialized.");
   Print("Trading symbol: ", g_symbol);
   Print("Magic number: ", InpMagicNumber);

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+

void OnDeinit(const int reason)
{
   ObjectDelete(0, BUTTON_NAME);

   Comment("");

   ChartRedraw();

   Print("CBoxTrader Test EA deinitialized. Reason=", reason);
}

//+------------------------------------------------------------------+
//| Keyboard events                                                  |
//+------------------------------------------------------------------+

void OnChartEvent(const int id,
                  const long &lparam,
                  const double &dparam,
                  const string &sparam)
{
   // Only handle key-down events.
   if(id != CHARTEVENT_KEYDOWN)
      return;

   // Space key has virtual-key code 32.
   if(lparam != 32) // space key
   if(lparam != 66) // B key
      return;

   // Ignore rapid key-repeat events while Space is held down.
   ulong now_ms = GetTickCount64();

   if(g_last_space_press_ms > 0 &&
      now_ms - g_last_space_press_ms < 350)
      return;

   g_last_space_press_ms = now_ms;

   HandleButtonClick();

   UpdateStatus();
   ChartRedraw();
}


//+------------------------------------------------------------------+
//| Expert tick                                                       |
//+------------------------------------------------------------------+

void OnTick()
{
   //--- Run actual CBoxTrader internal processing

   g_box_trader.OnTick();

   //--- Poll native button state

   if(ObjectFind(0, BUTTON_NAME) >= 0)
   {
      bool pressed = (bool)ObjectGetInteger(
         0,
         BUTTON_NAME,
         OBJPROP_STATE
      );

      if(pressed)
      {
         // Reset button immediately to make it a momentary button

         ObjectSetInteger(
            0,
            BUTTON_NAME,
            OBJPROP_STATE,
            false
         );

         HandleButtonClick();
      }
   }

   //--- Refresh displayed information

   UpdateStatus();
}

//+------------------------------------------------------------------+
