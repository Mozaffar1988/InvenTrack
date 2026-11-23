using System;
using System.Web.Helpers;
using System.Web.Mvc;

namespace InvenTrack.Services
{
    /// <summary>
    /// Anti-forgery check for AJAX calls that post JSON. The page renders
    /// @Html.AntiForgeryToken(); the script sends that value in the
    /// "RequestVerificationToken" header.
    /// </summary>
    [AttributeUsage(AttributeTargets.Method | AttributeTargets.Class)]
    public sealed class ValidateJsonAntiForgeryTokenAttribute : FilterAttribute, IAuthorizationFilter
    {
        public const string HeaderName = "RequestVerificationToken";

        public void OnAuthorization(AuthorizationContext filterContext)
        {
            var request = filterContext.HttpContext.Request;
            var cookie = request.Cookies[AntiForgeryConfig.CookieName];

            AntiForgery.Validate(
                cookie == null ? null : cookie.Value,
                request.Headers[HeaderName]);
        }
    }
}
