using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;
using System.Web.Mvc;
using System.Web.Optimization;
using System.Web.Routing;

namespace InvenTrack
{
    public class MvcApplication : System.Web.HttpApplication
    {
        protected void Application_Start()
        {
            AreaRegistration.RegisterAllAreas();
            FilterConfig.RegisterGlobalFilters(GlobalFilters.Filters);
            RouteConfig.RegisterRoutes(RouteTable.Routes);
            BundleConfig.RegisterBundles(BundleTable.Bundles);
        }

        // Errors outside MVC actions (routing, missing files, startup) are logged too.
        protected void Application_Error(object sender, EventArgs e)
        {
            Exception ex = Server.GetLastError();
            var http = ex as HttpException;
            if (http != null && http.GetHttpCode() == 404)
                return;   // a missing page is not an application error

            if (Context != null && Context.Items[InvenTrack.Services.ErrorHelper.LoggedFlag] != null)
                return;   // already logged by LogAndHandleErrorAttribute

            InvenTrack.Services.ErrorHelper.Log(ex);
        }
    }
}
