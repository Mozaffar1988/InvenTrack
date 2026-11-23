using System;

namespace InvenTrack.Extensions
{
    /// <summary>
    /// The project's standard display formats (as used on the PO sheet, GRN report
    /// and stock reports): 21-Nov-2026 and 21-Nov-2026 14:05.
    /// Display only - stored values are never changed.
    /// </summary>
    public static class DateFormat
    {
        public const string Date = "dd-MMM-yyyy";
        public const string DateTimeShort = "dd-MMM-yyyy HH:mm";

        /// <summary>Smallest date SQL Server's datetime type can store.</summary>
        public static readonly DateTime SqlMin = new DateTime(1753, 1, 1);

        public static string ToDisplayDate(this DateTime value)
        {
            return IsUnset(value) ? "" : value.ToString(Date);
        }

        public static string ToDisplayDate(this DateTime? value)
        {
            return value.HasValue ? value.Value.ToDisplayDate() : "";
        }

        public static string ToDisplayDateTime(this DateTime value)
        {
            return IsUnset(value) ? "" : value.ToString(DateTimeShort);
        }

        public static string ToDisplayDateTime(this DateTime? value)
        {
            return value.HasValue ? value.Value.ToDisplayDateTime() : "";
        }

        /// <summary>Date only when there is no time part, otherwise date and time.</summary>
        public static string ToDisplayAuto(this DateTime value)
        {
            if (IsUnset(value)) return "";
            return value.TimeOfDay.TotalSeconds < 1 ? value.ToString(Date) : value.ToString(DateTimeShort);
        }

        /// <summary>Formats a database value (DateTime, DBNull or null).</summary>
        public static string ToDisplayAuto(object dbValue)
        {
            if (dbValue == null || dbValue == DBNull.Value) return "";
            DateTime d;
            if (dbValue is DateTime) d = (DateTime)dbValue;
            else if (!DateTime.TryParse(Convert.ToString(dbValue), out d)) return Convert.ToString(dbValue);
            return d.ToDisplayAuto();
        }

        /// <summary>True for default(DateTime) or anything SQL Server cannot store.</summary>
        public static bool IsUnset(DateTime value)
        {
            return value < SqlMin;
        }
    }
}
