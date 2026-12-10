//+------------------------------------------------------------------+
//|                                              CBoxTrader.mqh      |
//|                        Box Trading Strategy with Visual Lines     |
//+------------------------------------------------------------------+
#property copyright "Your Name"
#property link      "https://www.mql5.com"
#property version   "1.00"

#ifndef CBOXTRADER_MQH
#define CBOXTRADER_MQH

#property strict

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
};

struct SBoxData
{
   datetime created_time;
   datetime open_time;
   datetime close_time;

   string   symbol;
   double   lot;
   string   note;

   double   ask;
   double   bid;

   double   buy_start_price;
   double   sell_start_price;

   int      positions_distance_points;
   int      number_of_positions;
   int      first_start_points;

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

      return NormalizeDouble(normalized, digits);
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
                 const string note,
                 const double buy_start,
                 const double sell_start,
                 const int distance_points,
                 const int number_of_positions,
                 const int first_start_points)
   {
      if(number_of_positions <= 0 ||
         distance_points <= 0)
      {
         Print("CBoxTrader: Invalid number of positions or distance.");
         return false;
      }

      if(!SymbolSelect(symbol, true))
      {
         Print("CBoxTrader: Cannot select symbol ", symbol);
         return false;
      }

      MqlTick tick;

      if(!SymbolInfoTick(symbol, tick) ||
         tick.ask <= 0.0 || tick.bid <= 0.0)
      {
         Print("CBoxTrader: Invalid market prices for ", symbol);
         return false;
      }

      double normalized_lot = NormalizeLot(symbol, lot);

      if(normalized_lot <= 0.0)
      {
         Print("CBoxTrader: Invalid lot size.");
         return false;
      }

      double point = GetPoint(symbol);

      int digits = GetDigits(symbol);

      if(point <= 0.0)
         return false;

      double b_start = NormalizePrice(symbol, buy_start);
      double s_start = NormalizePrice(symbol, sell_start);

      long stops_level = SymbolInfoInteger(
         symbol, SYMBOL_TRADE_STOPS_LEVEL
      );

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

      //--- Prepare new box

      int index = ArraySize(m_boxes);

      if(ArrayResize(m_boxes, index + 1) != index + 1)
         return false;

      m_boxes[index].created_time = TimeCurrent();
      m_boxes[index].open_time = 0;
      m_boxes[index].close_time = 0;

      m_boxes[index].symbol = symbol;
      m_boxes[index].lot = normalized_lot;
      m_boxes[index].note = note;

      m_boxes[index].ask = NormalizePrice(symbol, tick.ask);
      m_boxes[index].bid = NormalizePrice(symbol, tick.bid);

      m_boxes[index].buy_start_price = b_start;
      m_boxes[index].sell_start_price = s_start;

      m_boxes[index].positions_distance_points = distance_points;
      m_boxes[index].number_of_positions = number_of_positions;
      m_boxes[index].first_start_points = first_start_points;

      m_boxes[index].box_profit = 0.0;

      ArrayResize(m_boxes[index].buy, number_of_positions);
      ArrayResize(m_boxes[index].sell, number_of_positions);

      double distance = distance_points * point;

      //--- Prepare buy levels

      for(int i = 0; i < number_of_positions; i++)
      {
         m_boxes[index].buy[i].price =
            NormalizeDouble(b_start + i * distance, digits);

         m_boxes[index].buy[i].order_ticket = 0;
         m_boxes[index].buy[i].position_id = 0;
         m_boxes[index].buy[i].profit = 0.0;
      }

      //--- Prepare sell levels

      for(int i = 0; i < number_of_positions; i++)
      {
         m_boxes[index].sell[i].price =
            NormalizeDouble(s_start - i * distance, digits);

         m_boxes[index].sell[i].order_ticket = 0;
         m_boxes[index].sell[i].position_id = 0;
         m_boxes[index].sell[i].profit = 0.0;
      }

      //--- Configure trading

      m_trade.SetExpertMagicNumber(m_magic_number);
      m_trade.SetDeviationInPoints(20);
      m_trade.SetTypeFillingBySymbol(symbol);

      string order_comment = (note == "") ? m_comment : note;

      bool success = true;

      //--- Plant buy stops

      for(int i = 0; i < number_of_positions; i++)
      {
         if(!PlacePendingOrder(
            true,
            symbol,
            normalized_lot,
            m_boxes[index].buy[i].price,
            order_comment,
            m_boxes[index].buy[i].order_ticket))
         {
            success = false;
            break;
         }
      }

      //--- Plant sell stops

      if(success)
      {
         for(int i = 0; i < number_of_positions; i++)
         {
            if(!PlacePendingOrder(
               false,
               symbol,
               normalized_lot,
               m_boxes[index].sell[i].price,
               order_comment,
               m_boxes[index].sell[i].order_ticket))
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
         "open_time",
         "close_time",
         "box_profit",
         "ask",
         "bid",
         "note",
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

            m_boxes[i].open_time == 0
            ? ""
            : TimeToString(m_boxes[i].open_time,
                           TIME_DATE | TIME_SECONDS),

            m_boxes[i].close_time == 0
            ? ""
            : TimeToString(m_boxes[i].close_time,
                           TIME_DATE | TIME_SECONDS),

            DoubleToString(m_boxes[i].box_profit, 2),

            DoubleToString(m_boxes[i].ask, digits),
            DoubleToString(m_boxes[i].bid, digits),

            m_boxes[i].note,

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

         //--- Record first execution time

         if(first_execution > 0 &&
            m_boxes[b].open_time == 0)
         {
            m_boxes[b].open_time = first_execution;

            if(m_draw_lines)
            {
               string vline = BoxPrefix(b) + "VLINE";

               if(ObjectFind(0, vline) >= 0)
               {
                  ObjectMove(
                     0,
                     vline,
                     0,
                     first_execution,
                     0
                  );
               }
            }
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
      const string note,
      const double buy_start_price,
      const double sell_start_price,
      const int positions_distance_points,
      const int number_of_positions)
   {
      return PlantBox(
         symbol,
         lot,
         note,
         buy_start_price,
         sell_start_price,
         positions_distance_points,
         number_of_positions,
         -1
      );
   }

   //+--------------------------------------------------------------+
   //| Plant positions: relative to market                            |
   //+--------------------------------------------------------------+

   bool PlantPositions(
      const string symbol,
      const double lot,
      const string note,
      const int first_start_points,
      const int positions_distance_points,
      const int number_of_positions)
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

      double buy_start = NormalizePrice(
         symbol,
         ask + first_start_points * point
      );

      double sell_start = NormalizePrice(
         symbol,
         bid - first_start_points * point
      );

      return PlantBox(
         symbol,
         lot,
         note,
         buy_start,
         sell_start,
         positions_distance_points,
         number_of_positions,
         first_start_points
      );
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

#endif // CBOXTRADER_MQH
