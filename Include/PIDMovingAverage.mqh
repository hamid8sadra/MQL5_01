//+------------------------------------------------------------------+
//|                                             PIDMovingAverage.mqh |
//|                                  Copyright 2026, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, MetaQuotes Ltd."
#property link      "https://www.mql5.com"
#property version   "1.00"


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
