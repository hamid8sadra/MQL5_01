
//+------------------------------------------------------------------+
//| CBoxTrader_TestEA.mq5                                            |
//| Minimal Visual Strategy Tester for CBoxTrader                   |
//+------------------------------------------------------------------+
#property strict
#property version "1.00"


//=============================================================================== CBoxTrader.mqh START
#include <Trade/Trade.mqh>

//+------------------------------------------------------------------+
//| Data structures                                                   |
//+------------------------------------------------------------------+

struct SBoxLevel
{
   double price;
   ulong  order_ticket;
   ulong  position_id;
   double profit;
   string position_type; // BUY, SELL
};

struct SBoxData
{
   datetime created_time; // same as open time
   datetime close_time;

   string   symbol;
   double   lot;
   string   filters_names;  // comma-separated, default ""
   string   filters_values; // comma-separated, default ""

   double   ask;
   double   bid;

   double   buy_start_price;
   double   sell_start_price;

   int      positions_distance_points;
   int      number_of_positions;
   int      first_start_points;

   double   positions_distance_slope; // default 1.0
   double   lot_slope;                // default 1.0

   SBoxLevel buy[];
   SBoxLevel sell[];

   double   box_profit;
};

//+------------------------------------------------------------------+
//| CBoxTrader                                                        |
//+------------------------------------------------------------------+

class CBoxTrader
{
private:

   //--- Trading
   CTrade m_trade;

   int    m_magic_number;
   string m_comment;

   //--- Drawing settings
   int  m_box_levels_length;
   int  m_box_levels_width;
   int  m_box_border_width;
   int  m_box_font_size;
   bool m_draw_lines;

   //--- Box storage
   SBoxData m_boxes[];

   int m_box_counter;

   //--- General helpers

   double NormalizePrice(const string symbol,
                         const double price)
   {
      return NormalizeDouble(
         price,
         (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS)
      );
   }

   int GetDigits(const string symbol)
   {
      return (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   }

   double GetPoint(const string symbol)
   {
      return SymbolInfoDouble(symbol, SYMBOL_POINT);
   }

   double GetAsk(const string symbol)
   {
      MqlTick tick;

      if(!SymbolInfoTick(symbol, tick))
         return 0.0;

      return NormalizePrice(symbol, tick.ask);
   }

   double GetBid(const string symbol)
   {
      MqlTick tick;

      if(!SymbolInfoTick(symbol, tick))
         return 0.0;

      return NormalizePrice(symbol, tick.bid);
   }

   //--- Normalize lot according to symbol specifications

   double NormalizeLot(const string symbol,
                       const double lot)
   {
      double min_lot = SymbolInfoDouble(
         symbol, SYMBOL_VOLUME_MIN
      );

      double max_lot = SymbolInfoDouble(
         symbol, SYMBOL_VOLUME_MAX
      );

      double step = SymbolInfoDouble(
         symbol, SYMBOL_VOLUME_STEP
      );

      if(step <= 0.0 || lot < min_lot || lot > max_lot)
         return 0.0;

      double normalized =
         MathFloor(lot / step + 1e-8) * step;

      int digits = 0;
      double temp = step;

      while(digits < 8 &&
            MathAbs(temp - MathRound(temp)) > 1e-8)
      {
         temp *= 10.0;
         digits++;
      }

      normalized = NormalizeDouble(normalized, digits);

      if(normalized < min_lot || normalized > max_lot)
         return 0.0;

      return normalized;
   }

   //--- Unique chart object prefix

   string BoxPrefix(const int index)
   {
      return StringFormat(
         "CBT_%d_%d_",
         m_magic_number,
         index
      );
   }

   //--- Check trade server result

   bool TradeRequestSucceeded()
   {
      uint retcode = m_trade.ResultRetcode();

      return (
         retcode == TRADE_RETCODE_DONE ||
         retcode == TRADE_RETCODE_PLACED ||
         retcode == TRADE_RETCODE_DONE_PARTIAL
      );
   }

   //+--------------------------------------------------------------+
   //| Drawing helpers                                                |
   //+--------------------------------------------------------------+

   datetime GetLineEndTime(const datetime start)
   {
      int seconds = PeriodSeconds(_Period);

      if(seconds <= 0)
         seconds = 60;

      return start + seconds * MathMax(1, m_box_levels_length);
   }

   void DrawHorizontalLevel(const int box_index,
                            const bool is_buy,
                            const int level_index)
   {
      if(!m_draw_lines)
         return;

      SBoxLevel level;

      if(is_buy)
         level = m_boxes[box_index].buy[level_index];
      else
         level = m_boxes[box_index].sell[level_index];

      string side = is_buy ? "B_" : "S_";

      string prefix = BoxPrefix(box_index);

      string line_name = prefix + side +
                         "LINE_" + IntegerToString(level_index);

      string text_name = prefix + side +
                         "TEXT_" + IntegerToString(level_index);

      datetime start = m_boxes[box_index].created_time;
      datetime end   = GetLineEndTime(start);

      if(ObjectFind(0, line_name) < 0)
      {
         ObjectCreate(
            0,
            line_name,
            OBJ_TREND,
            0,
            start,
            level.price,
            end,
            level.price
         );
      }

      ObjectSetInteger(0, line_name, OBJPROP_COLOR, clrGray);
      ObjectSetInteger(0, line_name, OBJPROP_WIDTH,
                       m_box_levels_width);
      ObjectSetInteger(0, line_name, OBJPROP_STYLE, STYLE_DOT);
      ObjectSetInteger(0, line_name, OBJPROP_RAY_LEFT, false);
      ObjectSetInteger(0, line_name, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, line_name, OBJPROP_BACK, true);
      ObjectSetInteger(0, line_name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, line_name, OBJPROP_HIDDEN, true);

      if(ObjectFind(0, text_name) < 0)
      {
         ObjectCreate(
            0,
            text_name,
            OBJ_TEXT,
            0,
            start,
            level.price
         );
      }

      ObjectSetString(
         0,
         text_name,
         OBJPROP_TEXT,
         DoubleToString(level.profit, 2)
      );

      ObjectSetInteger(0, text_name, OBJPROP_COLOR, clrGray);
      ObjectSetInteger(0, text_name, OBJPROP_FONTSIZE,
                       m_box_font_size);
      ObjectSetInteger(0, text_name, OBJPROP_ANCHOR,
                       ANCHOR_LEFT_LOWER);
      ObjectSetInteger(0, text_name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, text_name, OBJPROP_HIDDEN, true);
   }

   void DrawBox(const int index)
   {
      if(!m_draw_lines)
         return;

      string prefix = BoxPrefix(index);

      string vline = prefix + "VLINE";
      string label = prefix + "LABEL";

      datetime start = m_boxes[index].created_time;

      if(ObjectFind(0, vline) < 0)
         ObjectCreate(0, vline, OBJ_VLINE, 0, start, 0);

      ObjectSetInteger(0, vline, OBJPROP_COLOR, clrGray);
      ObjectSetInteger(0, vline, OBJPROP_WIDTH,
                       m_box_border_width);
      ObjectSetInteger(0, vline, OBJPROP_BACK, true);
      ObjectSetInteger(0, vline, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, vline, OBJPROP_HIDDEN, true);

      if(ObjectFind(0, label) < 0)
      {
         ObjectCreate(
            0,
            label,
            OBJ_TEXT,
            0,
            start,
            ChartGetDouble(0, CHART_PRICE_MAX)
         );
      }

      ObjectSetInteger(0, label, OBJPROP_COLOR, clrGray);
      ObjectSetInteger(0, label, OBJPROP_FONTSIZE,
                       m_box_font_size);
      ObjectSetInteger(0, label, OBJPROP_ANCHOR,
                       ANCHOR_LEFT_LOWER);
      ObjectSetInteger(0, label, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, label, OBJPROP_HIDDEN, true);

      int nb = ArraySize(m_boxes[index].buy);
      int ns = ArraySize(m_boxes[index].sell);

      for(int i = 0; i < nb; i++)
         DrawHorizontalLevel(index, true, i);

      for(int i = 0; i < ns; i++)
         DrawHorizontalLevel(index, false, i);

      UpdateBoxLabel(index);
   }

   void UpdateBoxLabel(const int index)
   {
      if(!m_draw_lines)
         return;

      string prefix = BoxPrefix(index);

      string label = prefix + "LABEL";
      string vline = prefix + "VLINE";

      color c = clrGray;

      if(m_boxes[index].box_profit > 0.0)
         c = clrDodgerBlue;
      else if(m_boxes[index].box_profit < 0.0)
         c = clrRed;

      datetime label_time = m_boxes[index].created_time;

      double top_price = ChartGetDouble(
         0, CHART_PRICE_MAX
      );

      if(top_price <= 0.0)
         top_price = GetAsk(m_boxes[index].symbol);

      if(ObjectFind(0, label) >= 0)
      {
         ObjectMove(0, label, 0, label_time, top_price);

         ObjectSetString(
            0,
            label,
            OBJPROP_TEXT,
            DoubleToString(m_boxes[index].box_profit, 2)
            + "-" + IntegerToString(m_magic_number)
         );

         ObjectSetInteger(0, label, OBJPROP_COLOR, c);
      }

      if(ObjectFind(0, vline) >= 0)
         ObjectSetInteger(0, vline, OBJPROP_COLOR, c);
   }

   void UpdateLevelVisual(const int index,
                          const bool is_buy,
                          const int level_index)
   {
      if(!m_draw_lines)
         return;

      double profit;

      if(is_buy)
         profit = m_boxes[index].buy[level_index].profit;
      else
         profit = m_boxes[index].sell[level_index].profit;

      color c = clrGray;

      if(profit > 0.0)
         c = clrDodgerBlue;
      else if(profit < 0.0)
         c = clrRed;

      string side = is_buy ? "B_" : "S_";
      string prefix = BoxPrefix(index);

      string line_name = prefix + side +
                         "LINE_" + IntegerToString(level_index);

      string text_name = prefix + side +
                         "TEXT_" + IntegerToString(level_index);

      if(ObjectFind(0, line_name) >= 0)
         ObjectSetInteger(0, line_name, OBJPROP_COLOR, c);

      if(ObjectFind(0, text_name) >= 0)
      {
         ObjectSetString(
            0,
            text_name,
            OBJPROP_TEXT,
            DoubleToString(profit, 2)
         );

         ObjectSetInteger(0, text_name, OBJPROP_COLOR, c);
      }
   }

   void UpdateLines(const int index)
   {
      if(!m_draw_lines)
         return;

      if(m_boxes[index].close_time > 0)
         return;

      for(int i = 0; i < ArraySize(m_boxes[index].buy); i++)
         UpdateLevelVisual(index, true, i);

      for(int i = 0; i < ArraySize(m_boxes[index].sell); i++)
         UpdateLevelVisual(index, false, i);

      UpdateBoxLabel(index);
   }

   //+--------------------------------------------------------------+
   //| Trading and tracking helpers                                   |
   //+--------------------------------------------------------------+

   bool IsPendingOrderActive(const ulong ticket)
   {
      if(ticket == 0)
         return false;

      return OrderSelect(ticket);
   }

   bool IsPositionActive(const ulong position_id,
                         const string symbol)
   {
      if(position_id == 0)
         return false;

      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);

         if(ticket == 0)
            continue;

         if(PositionGetInteger(POSITION_IDENTIFIER) ==
            (long)position_id &&
            PositionGetString(POSITION_SYMBOL) == symbol)
         {
            return true;
         }
      }

      return false;
   }

   //--- Find the position identifier created by a pending order

   ulong FindPositionID(const ulong order_ticket,
                        datetime &execution_time)
   {
      if(order_ticket == 0)
         return 0;

      ulong result = 0;
      execution_time = 0;

      int total = HistoryDealsTotal();

      for(int i = 0; i < total; i++)
      {
         ulong deal = HistoryDealGetTicket(i);

         if(deal == 0)
            continue;

         if((ulong)HistoryDealGetInteger(deal, DEAL_ORDER)
            != order_ticket)
            continue;

         ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)
            HistoryDealGetInteger(deal, DEAL_ENTRY);

         if(entry != DEAL_ENTRY_IN &&
            entry != DEAL_ENTRY_INOUT)
            continue;

         ulong id = (ulong)HistoryDealGetInteger(
            deal, DEAL_POSITION_ID
         );

         if(id == 0)
            continue;

         datetime deal_time = (datetime)
            HistoryDealGetInteger(deal, DEAL_TIME);

         if(result == 0 || deal_time < execution_time)
         {
            result = id;
            execution_time = deal_time;
         }
      }

      return result;
   }

   //--- Calculate realized profit for a position identifier

   double GetRealizedProfit(const ulong position_id)
   {
      if(position_id == 0)
         return 0.0;

      double result = 0.0;

      int total = HistoryDealsTotal();

      for(int i = 0; i < total; i++)
      {
         ulong deal = HistoryDealGetTicket(i);

         if(deal == 0)
            continue;

         if((ulong)HistoryDealGetInteger(
            deal, DEAL_POSITION_ID) != position_id)
            continue;

         result += HistoryDealGetDouble(deal, DEAL_PROFIT);
         result += HistoryDealGetDouble(deal, DEAL_SWAP);
         result += HistoryDealGetDouble(deal, DEAL_COMMISSION);
         result += HistoryDealGetDouble(deal, DEAL_FEE);
      }

      return result;
   }

   //--- Calculate floating profit for an open position

   double GetFloatingProfit(const ulong position_id,
                            const string symbol)
   {
      if(position_id == 0)
         return 0.0;

      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);

         if(ticket == 0)
            continue;

         if((ulong)PositionGetInteger(POSITION_IDENTIFIER)
            != position_id)
            continue;

         if(PositionGetString(POSITION_SYMBOL) != symbol)
            continue;

         return PositionGetDouble(POSITION_PROFIT)
                + PositionGetDouble(POSITION_SWAP);
      }

      return 0.0;
   }

   //--- Refresh one level

   double RefreshLevel(SBoxLevel &level,
                       const string symbol,
                       datetime &first_execution)
   {
      datetime execution_time = 0;

      if(level.position_id == 0)
      {
         level.position_id = FindPositionID(
            level.order_ticket,
            execution_time
         );
      }
      else
      {
         FindPositionID(level.order_ticket, execution_time);
      }

      if(execution_time > 0 &&
         (first_execution == 0 ||
          execution_time < first_execution))
      {
         first_execution = execution_time;
      }

      double realized = GetRealizedProfit(level.position_id);

      double floating = GetFloatingProfit(
         level.position_id,
         symbol
      );

      level.profit = realized + floating;

      return level.profit;
   }

   //--- Check whether a box has any active orders or positions

   bool HasActiveTrades(const int index)
   {
      for(int i = 0; i < ArraySize(m_boxes[index].buy); i++)
      {
         if(IsPendingOrderActive(
            m_boxes[index].buy[i].order_ticket))
            return true;

         if(IsPositionActive(
            m_boxes[index].buy[i].position_id,
            m_boxes[index].symbol))
            return true;
      }

      for(int i = 0; i < ArraySize(m_boxes[index].sell); i++)
      {
         if(IsPendingOrderActive(
            m_boxes[index].sell[i].order_ticket))
            return true;

         if(IsPositionActive(
            m_boxes[index].sell[i].position_id,
            m_boxes[index].symbol))
            return true;
      }

      return false;
   }

   //--- Delete partially planted orders after an error

   void RollbackOrders(const int index)
   {
      for(int i = 0; i < ArraySize(m_boxes[index].buy); i++)
      {
         ulong ticket = m_boxes[index].buy[i].order_ticket;

         if(ticket > 0 && OrderSelect(ticket))
            m_trade.OrderDelete(ticket);
      }

      for(int i = 0; i < ArraySize(m_boxes[index].sell); i++)
      {
         ulong ticket = m_boxes[index].sell[i].order_ticket;

         if(ticket > 0 && OrderSelect(ticket))
            m_trade.OrderDelete(ticket);
      }
   }

   //--- Place one pending order

   bool PlacePendingOrder(const bool is_buy,
                          const string symbol,
                          const double lot,
                          const double price,
                          const string comment,
                          ulong &ticket)
   {
      bool result;

      if(is_buy)
      {
         result = m_trade.BuyStop(
            lot, price, symbol,
            0.0, 0.0,
            ORDER_TIME_GTC,
            0,
            comment
         );
      }
      else
      {
         result = m_trade.SellStop(
            lot, price, symbol,
            0.0, 0.0,
            ORDER_TIME_GTC,
            0,
            comment
         );
      }

      if(!result || !TradeRequestSucceeded())
      {
         Print(
            "CBoxTrader: Order placement failed. Symbol=",
            symbol,
            " Price=",
            price,
            " Retcode=",
            m_trade.ResultRetcode(),
            " ",
            m_trade.ResultRetcodeDescription()
         );

         return false;
      }

      ticket = m_trade.ResultOrder();

      if(ticket == 0)
      {
         Print("CBoxTrader: Server returned an invalid order ticket.");
         return false;
      }

      return true;
   }

   //--- Prepare and plant a complete box

   bool PlantBox(const string symbol,
                 const double lot,
                 const string filters_names,
                 const string filters_values,
                 const double buy_start,
                 const double sell_start,
                 const int distance_points,
                 const int number_of_positions,
                 const int first_start_points,
                 const double positions_distance_slope,
                 const double lot_slope)
   {
      if(number_of_positions <= 0 || distance_points <= 0 || lot <= 0.0 ||
         !MathIsValidNumber(positions_distance_slope) ||
         !MathIsValidNumber(lot_slope) ||
         positions_distance_slope <= 0.0 || lot_slope <= 0.0)
      {
         Print("CBoxTrader: Invalid box parameters.");
         return false;
      }

      if(!SymbolSelect(symbol, true))
      {
         Print("CBoxTrader: Cannot select symbol ", symbol);
         return false;
      }

      MqlTick tick;
      if(!SymbolInfoTick(symbol, tick) || tick.ask <= 0.0 || tick.bid <= 0.0)
      {
         Print("CBoxTrader: Invalid market prices for ", symbol);
         return false;
      }

      double point = GetPoint(symbol);
      double tick_size = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
      if(point <= 0.0)
         return false;
      if(tick_size <= 0.0)
         tick_size = point;

      int digits = GetDigits(symbol);
      double b_start = NormalizePrice(symbol, buy_start);
      double s_start = NormalizePrice(symbol, sell_start);

      long stops_level = SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
      double min_distance = stops_level * point;

      if(b_start < tick.ask + min_distance - point * 0.1)
      {
         Print("CBoxTrader: Buy start price violates stop distance.");
         return false;
      }

      if(s_start > tick.bid - min_distance + point * 0.1)
      {
         Print("CBoxTrader: Sell start price violates stop distance.");
         return false;
      }

      int index = ArraySize(m_boxes);
      if(ArrayResize(m_boxes, index + 1) != index + 1)
         return false;

      m_boxes[index].created_time = TimeCurrent();
      m_boxes[index].close_time = 0;
      m_boxes[index].symbol = symbol;
      m_boxes[index].lot = lot;
      m_boxes[index].filters_names = filters_names;
      m_boxes[index].filters_values = filters_values;
      m_boxes[index].ask = NormalizePrice(symbol, tick.ask);
      m_boxes[index].bid = NormalizePrice(symbol, tick.bid);
      m_boxes[index].buy_start_price = b_start;
      m_boxes[index].sell_start_price = s_start;
      m_boxes[index].positions_distance_points = distance_points;
      m_boxes[index].number_of_positions = number_of_positions;
      m_boxes[index].first_start_points = first_start_points;
      m_boxes[index].positions_distance_slope = positions_distance_slope;
      m_boxes[index].lot_slope = lot_slope;
      m_boxes[index].box_profit = 0.0;
      ArrayResize(m_boxes[index].buy, 0);
      ArrayResize(m_boxes[index].sell, 0);

      m_trade.SetExpertMagicNumber(m_magic_number);
      m_trade.SetDeviationInPoints(20);
      m_trade.SetTypeFillingBySymbol(symbol);

      // The order comment is class-level metadata. Filter values are stored in SBoxData.
      string order_comment = m_comment;
      bool success = true;
      double buy_price = b_start;
      double sell_price = s_start;

      for(int i = 0; i < number_of_positions; i++)
      {
         // The first level stays at the supplied start price.
         // Each following gap uses distance_points * slope^(level_index - 1).
         double raw_distance = 0.0;
         if(i > 0)
            raw_distance = (double)distance_points * MathPow(positions_distance_slope, i - 1);

         double raw_lot = lot * MathPow(lot_slope, i);
         double level_lot = 0.0;
         if(MathIsValidNumber(raw_lot) && raw_lot > 0.0)
            level_lot = NormalizeLot(symbol, raw_lot);

         bool valid_distance = (i == 0);
         double candidate_buy = buy_price;
         double candidate_sell = sell_price;

         if(i > 0 && MathIsValidNumber(raw_distance) &&
            raw_distance >= 1.0 &&
            raw_distance * point >= tick_size - point * 0.1 &&
            raw_distance <= 2147483647.0)
         {
            int level_distance = (int)raw_distance;
            candidate_buy = NormalizeDouble(buy_price + level_distance * point, digits);
            candidate_sell = NormalizeDouble(sell_price - level_distance * point, digits);
            valid_distance = (candidate_buy > buy_price && candidate_sell < sell_price);
         }

         // Advance the geometric price ladder even when this level's lot is invalid.
         // This prevents skipped lots from compressing the remaining price levels.
         if(valid_distance)
         {
            buy_price = candidate_buy;
            sell_price = candidate_sell;
         }
         else
         {
            continue;
         }

         // Invalid/too-small lots are skipped independently of the price ladder.
         if(level_lot <= 0.0)
            continue;

         // Buy side: append and place only if this level satisfies broker distance rules.
         if(candidate_buy >= tick.ask + min_distance - point * 0.1)
         {
            int n = ArraySize(m_boxes[index].buy);
            if(ArrayResize(m_boxes[index].buy, n + 1) != n + 1)
            {
               success = false;
               break;
            }

            m_boxes[index].buy[n].price = candidate_buy;
            m_boxes[index].buy[n].order_ticket = 0;
            m_boxes[index].buy[n].position_id = 0;
            m_boxes[index].buy[n].profit = 0.0;
            m_boxes[index].buy[n].position_type = "BUY";

            if(!PlacePendingOrder(true, symbol, level_lot, candidate_buy,
                                  order_comment, m_boxes[index].buy[n].order_ticket))
            {
               success = false;
               break;
            }
         }

         // Sell side: append and place only if this level satisfies broker distance rules.
         if(candidate_sell <= tick.bid - min_distance + point * 0.1)
         {
            int n = ArraySize(m_boxes[index].sell);
            if(ArrayResize(m_boxes[index].sell, n + 1) != n + 1)
            {
               success = false;
               break;
            }

            m_boxes[index].sell[n].price = candidate_sell;
            m_boxes[index].sell[n].order_ticket = 0;
            m_boxes[index].sell[n].position_id = 0;
            m_boxes[index].sell[n].profit = 0.0;
            m_boxes[index].sell[n].position_type = "SELL";

            if(!PlacePendingOrder(false, symbol, level_lot, candidate_sell,
                                  order_comment, m_boxes[index].sell[n].order_ticket))
            {
               success = false;
               break;
            }
         }
      }

      if(!success)
      {
         RollbackOrders(index);
         ArrayResize(m_boxes, index);
         return false;
      }

      if(ArraySize(m_boxes[index].buy) == 0 && ArraySize(m_boxes[index].sell) == 0)
      {
         ArrayResize(m_boxes, index);
         Print("CBoxTrader: No valid levels could be placed.");
         return false;
      }

      m_box_counter++;
      DrawBox(index);
      return true;
   }

   //+--------------------------------------------------------------+
   //| CSV helpers                                                     |
   //+--------------------------------------------------------------+

   string JoinPrices(const int index,
                     const bool is_buy)
   {
      string result = "";

      int digits = GetDigits(m_boxes[index].symbol);

      int count = is_buy
                  ? ArraySize(m_boxes[index].buy)
                  : ArraySize(m_boxes[index].sell);

      for(int i = 0; i < count; i++)
      {
         if(i > 0)
            result += ",";

         double price = is_buy
                        ? m_boxes[index].buy[i].price
                        : m_boxes[index].sell[i].price;

         result += DoubleToString(price, digits);
      }

      return result;
   }

   string JoinProfits(const int index,
                      const bool is_buy)
   {
      string result = "";

      int count = is_buy
                  ? ArraySize(m_boxes[index].buy)
                  : ArraySize(m_boxes[index].sell);

      for(int i = 0; i < count; i++)
      {
         if(i > 0)
            result += ",";

         double profit = is_buy
                         ? m_boxes[index].buy[i].profit
                         : m_boxes[index].sell[i].profit;

         result += DoubleToString(profit, 2);
      }

      return result;
   }

   //--- Write CSV file for a specific symbol

   bool SaveSymbolToCsv(const string symbol)
   {
      string filename = StringFormat(
         "BoxData_%d_%s.csv",
         m_magic_number,
         symbol
      );

      int handle = FileOpen(
         filename,
         FILE_WRITE | FILE_CSV | FILE_ANSI,
         ','
      );

      if(handle == INVALID_HANDLE)
      {
         Print(
            "CBoxTrader: FileOpen failed. Error=",
            GetLastError()
         );

         return false;
      }

      int digits = GetDigits(symbol);

      FileWrite(
         handle,
         "created_time",
         "close_time",
         "box_profit",
         "ask",
         "bid",
         "filters_names",
         "filters_values",
         "positions_distance_slope",
         "lot_slope",
         "buy_levels",
         "sell_levels",
         "buy_profits",
         "sell_profits",
         "buy_start_price",
         "sell_start_price",
         "positions_distance_points",
         "number_of_positions",
         "first_start_points"
      );

      for(int i = 0; i < ArraySize(m_boxes); i++)
      {
         if(m_boxes[i].symbol != symbol)
            continue;

         FileWrite(
            handle,

            TimeToString(m_boxes[i].created_time,
                         TIME_DATE | TIME_SECONDS),

            m_boxes[i].close_time == 0
            ? ""
            : TimeToString(m_boxes[i].close_time,
                           TIME_DATE | TIME_SECONDS),

            DoubleToString(m_boxes[i].box_profit, 2),

            DoubleToString(m_boxes[i].ask, digits),
            DoubleToString(m_boxes[i].bid, digits),

            m_boxes[i].filters_names,
            m_boxes[i].filters_values,
            DoubleToString(m_boxes[i].positions_distance_slope, 8),
            DoubleToString(m_boxes[i].lot_slope, 8),

            JoinPrices(i, true),
            JoinPrices(i, false),

            JoinProfits(i, true),
            JoinProfits(i, false),

            DoubleToString(m_boxes[i].buy_start_price, digits),
            DoubleToString(m_boxes[i].sell_start_price, digits),

            m_boxes[i].positions_distance_points,
            m_boxes[i].number_of_positions,
            m_boxes[i].first_start_points
         );
      }

      FileClose(handle);

      Print("CBoxTrader: Saved ", filename);

      return true;
   }

public:

   //+--------------------------------------------------------------+
   //| Constructor                                                    |
   //+--------------------------------------------------------------+

   CBoxTrader()
   {
      m_magic_number = 0;
      m_comment = "";

      m_box_levels_length = 200;
      m_box_levels_width = 1;
      m_box_border_width = 1;
      m_box_font_size = 8;

      m_draw_lines = true;

      m_box_counter = 0;

      ArrayResize(m_boxes, 0);
   }

   //+--------------------------------------------------------------+
   //| Destructor                                                     |
   //+--------------------------------------------------------------+

   ~CBoxTrader()
   {
   }

   //+--------------------------------------------------------------+
   //| Initialization                                                 |
   //+--------------------------------------------------------------+

   void OnCreate(const int magic_number,
                 const string comment = "",
                 const int box_levels_length = 200,
                 const int box_levels_width = 1,
                 const int box_border_width = 1,
                 const int box_font_size = 8,
                 const bool draw_lines = true)
   {
      m_magic_number = magic_number;

      m_comment = (comment == "")
                  ? IntegerToString(magic_number)
                  : comment;

      m_box_levels_length = MathMax(1, box_levels_length);
      m_box_levels_width = MathMax(1, box_levels_width);
      m_box_border_width = MathMax(1, box_border_width);
      m_box_font_size = MathMax(1, box_font_size);

      m_draw_lines = draw_lines;

      m_trade.SetExpertMagicNumber(m_magic_number);
      m_trade.SetDeviationInPoints(20);
      m_trade.LogLevel(LOG_LEVEL_ERRORS);
   }

   //+--------------------------------------------------------------+
   //| OnTick                                                         |
   //+--------------------------------------------------------------+

   void OnTick()
   {
      if(ArraySize(m_boxes) == 0)
         return;

      //--- Refresh deal history once per tick

      if(!HistorySelect(0, TimeCurrent()))
         return;

      for(int b = 0; b < ArraySize(m_boxes); b++)
      {
         if(m_boxes[b].close_time > 0)
            continue;

         datetime first_execution = 0;

         double total_profit = 0.0;

         //--- Refresh buy levels

         for(int i = 0; i < ArraySize(m_boxes[b].buy); i++)
         {
            total_profit += RefreshLevel(
               m_boxes[b].buy[i],
               m_boxes[b].symbol,
               first_execution
            );
         }

         //--- Refresh sell levels

         for(int i = 0; i < ArraySize(m_boxes[b].sell); i++)
         {
            total_profit += RefreshLevel(
               m_boxes[b].sell[i],
               m_boxes[b].symbol,
               first_execution
            );
         }

         m_boxes[b].box_profit = total_profit;

         //--- Update visuals

         UpdateLines(b);

         //--- Close detection

         if(!HasActiveTrades(b))
         {
            m_boxes[b].close_time = TimeCurrent();

            // Final update before freezing the drawings

            UpdateLines(b);
         }
      }
   }

   //+--------------------------------------------------------------+
   //| Plant positions: explicit prices                               |
   //+--------------------------------------------------------------+

   bool PlantPositions(
      const string symbol,
      const double lot,
      const string filters_names,
      const double buy_start_price,
      const double sell_start_price,
      const int positions_distance_points,
      const int number_of_positions,
      const string filters_values = "",
      const double positions_distance_slope = 1.0,
      const double lot_slope = 1.0)
   {
      return PlantBox(
         symbol, lot, filters_names, filters_values,
         buy_start_price, sell_start_price,
         positions_distance_points, number_of_positions, -1,
         positions_distance_slope, lot_slope);
   }

   //+--------------------------------------------------------------+
   //| Plant positions: relative to market                            |
   //+--------------------------------------------------------------+

   bool PlantPositions(
      const string symbol,
      const double lot,
      const string filters_names,
      const int first_start_points,
      const int positions_distance_points,
      const int number_of_positions,
      const string filters_values = "",
      const double positions_distance_slope = 1.0,
      const double lot_slope = 1.0)
   {
      if(first_start_points <= 0)
      {
         Print("CBoxTrader: first_start_points must be positive.");
         return false;
      }

      double ask = GetAsk(symbol);
      double bid = GetBid(symbol);
      double point = GetPoint(symbol);
      if(ask <= 0.0 || bid <= 0.0 || point <= 0.0)
         return false;

      double buy_start = NormalizePrice(symbol, ask + first_start_points * point);
      double sell_start = NormalizePrice(symbol, bid - first_start_points * point);

      return PlantBox(
         symbol, lot, filters_names, filters_values,
         buy_start, sell_start,
         positions_distance_points, number_of_positions, first_start_points,
         positions_distance_slope, lot_slope);
   }

   //+--------------------------------------------------------------+
   //| Close all positions and remove pending orders                  |
   //+--------------------------------------------------------------+

   void CloseAllPositionsAndRemoveOrders()
   {
      m_trade.SetExpertMagicNumber(m_magic_number);

      //--- Close positions

      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);

         if(ticket == 0)
            continue;

         if(PositionGetInteger(POSITION_MAGIC) != m_magic_number)
            continue;

         if(!m_trade.PositionClose(ticket) ||
            !TradeRequestSucceeded())
         {
            Print(
               "CBoxTrader: PositionClose failed. Ticket=",
               ticket,
               " Retcode=",
               m_trade.ResultRetcode()
            );
         }
      }

      //--- Delete all pending orders

      for(int i = OrdersTotal() - 1; i >= 0; i--)
      {
         ulong ticket = OrderGetTicket(i);

         if(ticket == 0)
            continue;

         if(OrderGetInteger(ORDER_MAGIC) != m_magic_number)
            continue;

         if(!m_trade.OrderDelete(ticket) ||
            !TradeRequestSucceeded())
         {
            Print(
               "CBoxTrader: OrderDelete failed. Ticket=",
               ticket,
               " Retcode=",
               m_trade.ResultRetcode()
            );
         }
      }

      // Boxes are deliberately NOT marked closed here.
      // OnTick will determine when all their trades are actually closed.
   }

   //+--------------------------------------------------------------+
   //| Export all boxes to CSV                                        |
   //+--------------------------------------------------------------+

   bool SaveToCsv()
   {
      if(ArraySize(m_boxes) == 0)
      {
         Print("CBoxTrader: No box data to save.");
         return false;
      }

      string symbols[];

      int count = 0;

      //--- Collect unique symbols

      for(int i = 0; i < ArraySize(m_boxes); i++)
      {
         bool found = false;

         for(int j = 0; j < count; j++)
         {
            if(symbols[j] == m_boxes[i].symbol)
            {
               found = true;
               break;
            }
         }

         if(!found)
         {
            ArrayResize(symbols, count + 1);
            symbols[count] = m_boxes[i].symbol;
            count++;
         }
      }

      bool success = true;

      for(int i = 0; i < count; i++)
      {
         if(!SaveSymbolToCsv(symbols[i]))
            success = false;
      }

      return success;
   }
};



//=============================================================================== CBoxTrader.mqh END
//=============================================================================== CheckLicense START
bool CheckLicense()
{
   // Expiration date
   if(TimeLocal() >= D'2026.12.30 00:00')
   {
      Print("License expired.");
      return false;
   }

   // Tester or Demo only
   bool is_tester = MQLInfoInteger(MQL_TESTER);
   bool is_demo   = AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_DEMO;

   if(!is_tester && !is_demo)
   {
      Print("Real accounts are not supported.");
      return false;
   }

   return true;
}
//=============================================================================== CheckLicense END

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+

//input group "=== CBoxTrader Configuration ==="

 int    InpMagicNumber       = 0;
 string InpComment           = "";

//input group "=== Drawing Settings ==="

 int    InpBoxLevelsLength   = 50;
 int    InpBoxLevelsWidth    = 1;
 int    InpBoxBorderWidth    = 1;
 int    InpBoxFontSize       = 8;
 bool   InpDrawLines         = false;

input group "=== Trading Settings ==="

 string InpSymbol          = "";       // Empty = chart symbol
input double InpLot        = 0.05;
 double InpLotSlope   = 1.0;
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

input int InpPoints           = 100;
 int    InpFirstStartPoints  = InpPoints;
 int    InpDistancePoints    = InpPoints;
 double InpPositionsDistanceSlope = 1.0;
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

   //Comment(status);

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
   if(!CheckLicense()){return INIT_FAILED;} // CheckLicense
      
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
