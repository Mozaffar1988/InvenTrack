using System;
using System.Configuration;
using System.Web.Mvc;

namespace InvenTrack.Controllers
{
    public class BaseController : Controller
    {
        protected string connectionString =
    ConfigurationManager
    .ConnectionStrings["InvenTrackConnection"]
    .ConnectionString;
        protected override void OnActionExecuting(
            ActionExecutingContext filterContext)
        {
            string controller =
    filterContext.ActionDescriptor
    .ControllerDescriptor.ControllerName;

            if (controller == "Home")
            {
                base.OnActionExecuting(filterContext);
                return;
            }

            // Session Check
            if (Session["UserID"] == null)
            {
                filterContext.Result =
                    RedirectToAction(
                        "Login",
                        "Home");

                return;
            }

            base.OnActionExecuting(filterContext);
        }

        protected int UserID
        {
            get
            {
                return Convert.ToInt32(
                    Session["UserID"] ?? 0);
            }
        }

        protected int CompanyID
        {
            get
            {
                return Convert.ToInt32(
                    Session["CompanyID"] ?? 0);
            }
        }

        protected int BusinessID
        {
            get
            {
                return Convert.ToInt32(
                    Session["BusinessID"] ?? 0);
            }
        }

        protected int DomainID
        {
            get
            {
                return Convert.ToInt32(
                    Session["DomainID"] ?? 0);
            }
        }

        protected string UserName
        {
            get
            {
                return Convert.ToString(
                    Session["UserName"]);
            }
        }

        /// <summary>True when the signed-in user has the Administrator role.</summary>
        protected bool IsAdmin
        {
            get
            {
                return string.Equals(
                    Convert.ToString(Session["RoleName"]),
                    "Administrator",
                    StringComparison.OrdinalIgnoreCase);
            }
        }
    }
}