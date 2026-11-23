using System.Web.Mvc;

namespace InvenTrack
{
    public class FilterConfig
    {
        public static void RegisterGlobalFilters(GlobalFilterCollection filters)
        {
            // logs every unhandled exception, then shows Views/Shared/Error.cshtml
            filters.Add(new InvenTrack.Services.LogAndHandleErrorAttribute());
        }
    }
}
