using System;
using InvenTrack.Extensions;
using System.IO;
using System.Linq;
using System.Web;
using System.Web.Mvc;
using InvenTrack.Models.Settings;
using InvenTrack.Services;

namespace InvenTrack.Controllers
{
    /// <summary>
    /// Admin page to edit the company name, contact details, currency and logo.
    /// </summary>
    public class CompanySettingsController : BaseController
    {
        private const int MaxLogoBytes = 2 * 1024 * 1024;
        private const string UploadFolder = "~/Content/uploads";
        private static readonly string[] AllowedExtensions = { ".png", ".jpg", ".jpeg", ".gif" };

        protected override void OnActionExecuting(ActionExecutingContext filterContext)
        {
            base.OnActionExecuting(filterContext);

            // BaseController already redirected anonymous users; block non-admins here.
            if (filterContext.Result == null && !IsAdmin)
            {
                TempData["CompanySettingsDenied"] = "Only an Administrator can change company settings.";
                filterContext.Result = RedirectToAction("DashboardV1", "Home");
            }
        }

        [HttpGet]
        public ActionResult Index()
        {
            CompanySettingsService.Refresh();
            return View(CompanySettingsService.Current);
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public ActionResult Index(CompanySettings model, HttpPostedFileBase logo, bool removeLogo = false)
        {
            string newLogoPath = null;

            if (logo != null && logo.ContentLength > 0)
            {
                string error = ValidateLogo(logo);
                if (error != null)
                {
                    ModelState.AddModelError("LogoPath", error);
                }
            }

            if (!ModelState.IsValid)
            {
                model.LogoPath = CompanySettingsService.Current.LogoPath;
                return View(model);
            }

            string oldLogo = CompanySettingsService.Current.LogoPath;

            if (logo != null && logo.ContentLength > 0)
            {
                newLogoPath = SaveLogo(logo);
            }
            else if (removeLogo)
            {
                newLogoPath = CompanySettings.DefaultLogo;
            }

            model.LogoPath = newLogoPath;   // null = keep the current logo

            try
            {
                CompanySettingsService.Save(model, UserID);
            }
            catch (Exception ex)
            {
                if (newLogoPath != null && newLogoPath != CompanySettings.DefaultLogo)
                    DeleteUploadedFile(newLogoPath);

                ModelState.AddModelError("", ErrorHelper.Friendly(ex, "save the settings"));
                model.LogoPath = oldLogo;
                return View(model);
            }

            if (newLogoPath != null && oldLogo != newLogoPath)
                DeleteUploadedFile(oldLogo);

            TempData["CompanySettingsSaved"] = "Company settings saved.";
            return RedirectToAction("Index");
        }

        private static string ValidateLogo(HttpPostedFileBase file)
        {
            string ext = Path.GetExtension(file.FileName ?? "").ToLowerInvariant();

            if (!AllowedExtensions.Contains(ext))
                return "Logo must be a PNG, JPG or GIF image.";

            if (file.ContentLength > MaxLogoBytes)
                return "Logo must be 2 MB or smaller.";

            // Make sure the bytes really are an image, not a renamed file.
            try
            {
                using (var img = System.Drawing.Image.FromStream(file.InputStream, false, true))
                {
                    if (img.Width < 16 || img.Height < 16)
                        return "Logo is too small (minimum 16 x 16 pixels).";
                }
            }
            catch (ArgumentException)
            {
                return "The uploaded file is not a valid image.";
            }
            finally
            {
                file.InputStream.Position = 0;
            }

            return null;
        }

        private string SaveLogo(HttpPostedFileBase file)
        {
            string folder = Server.MapPath(UploadFolder);
            Directory.CreateDirectory(folder);

            string ext = Path.GetExtension(file.FileName).ToLowerInvariant();
            string name = "company-logo-" + DateTime.Now.ToString("yyyyMMddHHmmss") + ext;

            file.SaveAs(Path.Combine(folder, name));
            return UploadFolder + "/" + name;
        }

        /// <summary>Deletes a previously uploaded logo; never touches files outside the upload folder.</summary>
        private void DeleteUploadedFile(string virtualPath)
        {
            if (string.IsNullOrWhiteSpace(virtualPath) ||
                !virtualPath.StartsWith(UploadFolder + "/", StringComparison.OrdinalIgnoreCase))
                return;

            try
            {
                string fullPath = Server.MapPath(virtualPath);
                string uploadRoot = Path.GetFullPath(Server.MapPath(UploadFolder));
                if (Path.GetFullPath(fullPath).StartsWith(uploadRoot, StringComparison.OrdinalIgnoreCase)
                    && System.IO.File.Exists(fullPath))
                {
                    System.IO.File.Delete(fullPath);
                }
            }
            catch (IOException)
            {
                // a locked old logo is harmless; leave it
            }
        }
    }
}
