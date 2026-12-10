
#ifndef C_TIME_FILTER_MQH
#define C_TIME_FILTER_MQH

class CTimeFilter
{
private:
   int m_trading_start_minute;
   int m_trading_duration_minutes;

   int m_blocked_start_minute_1;
   int m_blocked_duration_minutes_1;

   int m_blocked_start_minute_2;
   int m_blocked_duration_minutes_2;

   bool IsWithinRange(
      const int current_minute,
      const int start_minute,
      const int duration_minutes
   )
   {
      if(duration_minutes <= 0)
         return false;

      if(duration_minutes >= 1440)
         return true;

      int elapsed = (current_minute - start_minute + 1440) % 1440;

      return (elapsed < duration_minutes);
   }

   int NormalizeMinute(const int hour, const int minute)
   {
      int total = hour * 60 + minute;
      return ((total % 1440) + 1440) % 1440;
   }

public:
   // All times use the broker/server time.

   void Configure(
      const int trading_start_hour,
      const int trading_start_minute,
      const int trading_duration_minutes,

      const int blocked_start_hour_1,
      const int blocked_start_minute_1,
      const int blocked_duration_minutes_1,

      const int blocked_start_hour_2,
      const int blocked_start_minute_2,
      const int blocked_duration_minutes_2
   )
   {
      m_trading_start_minute = NormalizeMinute(
         trading_start_hour,
         trading_start_minute
      );

      m_trading_duration_minutes = trading_duration_minutes;

      m_blocked_start_minute_1 = NormalizeMinute(
         blocked_start_hour_1,
         blocked_start_minute_1
      );

      m_blocked_duration_minutes_1 = blocked_duration_minutes_1;

      m_blocked_start_minute_2 = NormalizeMinute(
         blocked_start_hour_2,
         blocked_start_minute_2
      );

      m_blocked_duration_minutes_2 = blocked_duration_minutes_2;
   }

   bool IsAllowed(const datetime current_time)
   {
      MqlDateTime time_parts;
      TimeToStruct(current_time, time_parts);

      int current_minute =
         time_parts.hour * 60 + time_parts.min;

      // Blocked ranges have priority.
      if(IsWithinRange(
         current_minute,
         m_blocked_start_minute_1,
         m_blocked_duration_minutes_1
      ))
         return false;

      if(IsWithinRange(
         current_minute,
         m_blocked_start_minute_2,
         m_blocked_duration_minutes_2
      ))
         return false;

      // Check the trading window.
      return IsWithinRange(
         current_minute,
         m_trading_start_minute,
         m_trading_duration_minutes
      );
   }

   bool IsAllowed()
   {
      return IsAllowed(TimeCurrent());
   }
};

#endif
/*
Usage example:

#include "CTimeFilter.mqh"

CTimeFilter time_filter;

int OnInit()
{
   time_filter.Configure(
      8, 0, 600,    // Trading: 08:00, duration 10 hours
      12, 0, 60,    // Blocked 1: 12:00, duration 1 hour
      16, 30, 30    // Blocked 2: 16:30, duration 30 minutes
   );

   return INIT_SUCCEEDED;
}

void OnTick()
{
   if(!time_filter.IsAllowed())
      return;

   // Trading logic
}

*/