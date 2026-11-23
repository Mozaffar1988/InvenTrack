using System;
using System.Data.SqlClient;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Web;
using System.Web.Hosting;
using System.Web.Mvc;

namespace InvenTrack.Services
{
    /// <summary>
    /// Turns exceptions into messages that are safe to show users, and logs the
    /// full technical details for developers.
    ///
    /// Log file: App_Data/Logs/errors-yyyyMMdd.log (App_Data is never served to browsers).
    /// Messages are also written to Trace, so they appear in the Visual Studio Output window.
    /// </summary>
    public static class ErrorHelper
    {
        private static readonly object FileLock = new object();

        /// <summary>HttpContext.Items key: set once an exception of this request was logged.</summary>
        public const string LoggedFlag = "InvenTrack.ErrorLogged";

        /// <summary>
        /// A message for the user. Business-rule messages raised by stored procedures
        /// (THROW 50001 / RAISERROR) are shown as they are; anything technical is logged
        /// and replaced by a plain explanation.
        /// </summary>
        public static string Friendly(Exception ex, string action = "complete the request")
        {
            if (ex == null) return "Something went wrong.";

            // validation messages written for the user: show as they are, no log entry
            if (ex is UserInputException) return ex.Message;

            SqlException sql = FindSqlException(ex);
            if (sql != null)
            {
                // 50000+ = messages written for users inside our stored procedures
                if (sql.Number >= 50000)
                    return sql.Message;

                Log(ex);

                switch (sql.Number)
                {
                    case 2627:
                    case 2601:
                        return "This record already exists. Please use a different code or name.";
                    case 547:
                        return "One of the selected values is not valid, or the record is used elsewhere.";
                    case 515:
                        return "A required field is missing. Please fill in all required fields.";
                    case 8152:
                    case 2628:
                        return "One of the values is too long. Please shorten it and try again.";
                    case 245:
                    case 8114:
                        return "One of the values has the wrong format.";
                    case -2:
                        return "The database took too long to respond. Please try again.";
                    case -1:
                    case 2:
                    case 53:
                    case 4060:
                    case 18456:
                        return "Cannot connect to the database. Please contact the administrator.";
                }

                return "Could not " + action + " because of a database error. The details were logged for the administrator.";
            }

            if (ex is FormatException || ex is InvalidCastException || ex is OverflowException)
            {
                Log(ex);
                return "One of the values entered has the wrong format.";
            }

            Log(ex);
            return "Could not " + action + ". The details were logged for the administrator.";
        }

        /// <summary>Writes the full exception (with request URL and user) to Trace and the log file.</summary>
        public static void Log(Exception ex)
        {
            if (ex == null) return;

            var sb = new StringBuilder();
            sb.Append('[').Append(DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")).Append("] ");

            HttpContext ctx = HttpContext.Current;
            if (ctx != null)
            {
                try
                {
                    sb.Append(ctx.Request.HttpMethod).Append(' ').Append(ctx.Request.RawUrl);
                    if (ctx.Session != null && ctx.Session["UserName"] != null)
                        sb.Append("  user=").Append(ctx.Session["UserName"]);
                }
                catch (HttpException)
                {
                    // request details not available (e.g. during application start)
                }
            }

            sb.AppendLine().AppendLine(ex.ToString()).AppendLine(new string('-', 80));
            string text = sb.ToString();

            Trace.TraceError(text);

            try
            {
                string folder = HostingEnvironment.MapPath("~/App_Data/Logs");
                if (folder == null) return;
                Directory.CreateDirectory(folder);
                string file = Path.Combine(folder, "errors-" + DateTime.Now.ToString("yyyyMMdd") + ".log");
                lock (FileLock)
                {
                    File.AppendAllText(file, text, Encoding.UTF8);
                }
            }
            catch (Exception logEx)
            {
                // never let logging break the request; keep it visible while debugging
                Trace.TraceError("Error log could not be written: " + logEx.Message);
            }
        }

        private static SqlException FindSqlException(Exception ex)
        {
            for (Exception e = ex; e != null; e = e.InnerException)
            {
                var sql = e as SqlException;
                if (sql != null) return sql;
            }
            return null;
        }
    }

    /// <summary>
    /// A validation problem with what the user entered. Its message is shown to
    /// the user as it is (see ErrorHelper.Friendly).
    /// </summary>
    public class UserInputException : Exception
    {
        public UserInputException(string message) : base(message) { }

        /// <summary>Throws when the text is empty.</summary>
        public static void Required(string value, string fieldName)
        {
            if (string.IsNullOrWhiteSpace(value))
                throw new UserInputException(fieldName + " is required.");
        }

        /// <summary>Throws when no option was selected (id 0 or less).</summary>
        public static void Selected(long id, string fieldName)
        {
            if (id <= 0)
                throw new UserInputException("Please select " + fieldName + ".");
        }
    }

    /// <summary>
    /// Global MVC filter: logs every unhandled exception, then shows the friendly
    /// Error view (when customErrors is On / RemoteOnly for remote users).
    /// </summary>
    public class LogAndHandleErrorAttribute : HandleErrorAttribute
    {
        public override void OnException(ExceptionContext filterContext)
        {
            if (filterContext != null && !filterContext.ExceptionHandled)
            {
                ErrorHelper.Log(filterContext.Exception);
                filterContext.HttpContext.Items[ErrorHelper.LoggedFlag] = true;   // Application_Error skips it
            }

            base.OnException(filterContext);
        }
    }
}
