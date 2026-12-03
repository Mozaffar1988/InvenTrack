using System;
using InvenTrack.Services;
using System.Collections.Generic;
using System.Configuration;
using System.Data.SqlClient;
using System.Web.Mvc;
using InvenTrack.Extensions;
using InvenTrack.Models;
using InvenTrack.Models.CoreSetup;

namespace InvenTrack.Controllers.CoreSetup
{
    public class UserSetupController : BaseController
    {
        protected override void OnActionExecuting(ActionExecutingContext filterContext)
        {
            base.OnActionExecuting(filterContext);

            // Creating users (and their passwords) is an Administrator task;
            // BaseController already redirected anonymous users.
            if (filterContext.Result == null && !IsAdmin)
            {
                TempData["CompanySettingsDenied"] = "Only an Administrator can manage users.";
                filterContext.Result = RedirectToAction("DashboardV1", "Home");
            }
        }

        #region CREATE

        public ActionResult Create()
        {
            UserSetupModel model = new UserSetupModel();

            LoadDropDown(model);

            model.UserSetup.Status = 1;
            model.UserSetup.Login = true;

            //return View(model);
            return View("~/Views/CoreSetup/UserSetup/Create.cshtml", model);
        }


        [HttpPost]
        [ValidateAntiForgeryToken]
        public ActionResult Create(UserSetupModel model)
        {
            try
            {
                UserInputException.Required(model.UserSetup.UserName, "User name");
                UserInputException.Required(model.UserSetup.Password, "Password");
                if (model.UserSetup.Password.Length < 6)
                    throw new UserInputException("Password must be at least 6 characters.");

                SaveUser(model.UserSetup);

                TempData.Put("ResponseMessage",
                    new ResponseModel
                    {
                        Message = "User Saved Successfully",
                        Type = ResponseTypes.Success
                    });

                return RedirectToAction("Create");
            }
            catch (Exception ex)
            {
                TempData.Put("ResponseMessage",
                    new ResponseModel
                    {
                        Message = ErrorHelper.Friendly(ex, "save"),
                        Type = ResponseTypes.Error
                    });

                LoadDropDown(model);

                // the view is not in the default Views/UserSetup folder
                return View("~/Views/CoreSetup/UserSetup/Create.cshtml", model);
            }
        }

        #endregion

        #region SAVE USER

        private void SaveUser(UserSetup user)
        {
            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                // The password is never stored as typed: a random salt is
                // generated and only SHA-256(salt + password) is saved.
                // Login_ValidateUser checks it the same way.
                string query = @"

                DECLARE @Salt varchar(64) =
                    CONVERT(varchar(64),
                        HASHBYTES('SHA2_256', CAST(NEWID() AS varchar(36))), 2);

                INSERT INTO User_Setup
                (
                    UserName,
                    Password,
                    PasswordSalt,
                    DomainID,
                    Status,
                    CompanyID,
                    Login,
                    IsBlocked,
                    UserLanguageID,
                    FullName,
                    BusinessID,
                    EmailAddress,
                    UserCode,
                    CreationDate
                )

                VALUES
                    (
                        @UserName,
                        CONVERT(varchar(64),
                            HASHBYTES('SHA2_256', @Salt + @Password), 2),
                        @Salt,
                        @DomainID,
                        @Status,
                        @CompanyID,
                        @Login,
                        @IsBlocked,
                        @UserLanguageID,
                        @FullName,
                        @BusinessID,
                        @EmailAddress,
                        @UserCode,
                        GETDATE()
                    )";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                cmd.Parameters.AddWithValue("@UserName",
                    user.UserName);

                // varchar to match the hashing done by Login_ValidateUser
                cmd.Parameters.Add("@Password", System.Data.SqlDbType.VarChar, 100)
                    .Value = user.Password ?? "";

                cmd.Parameters.AddWithValue("@DomainID",
                    user.DomainID);

                cmd.Parameters.AddWithValue("@Status",
                    user.Status);

                cmd.Parameters.AddWithValue("@CompanyID",
                    user.CompanyID ?? (object)DBNull.Value);

                // the "Login" and "Blocked" check boxes on the form were ignored before
                cmd.Parameters.AddWithValue("@Login",
                    user.Login);

                cmd.Parameters.AddWithValue("@IsBlocked",
                    user.IsBlocked);

                cmd.Parameters.AddWithValue("@UserLanguageID",
                    user.UserLanguageID ?? (object)DBNull.Value);

                cmd.Parameters.AddWithValue("@FullName",
                    user.FullName ?? (object)DBNull.Value);

                cmd.Parameters.AddWithValue("@BusinessID",
                    user.BusinessID ?? (object)DBNull.Value);

                cmd.Parameters.AddWithValue("@EmailAddress",
                    user.EmailAddress ?? (object)DBNull.Value);

                cmd.Parameters.AddWithValue("@UserCode",
                    user.UserCode ?? (object)DBNull.Value);

                con.Open();

                cmd.ExecuteNonQuery();

                con.Close();
            }
        }

        #endregion

        #region LOAD DROPDOWN

        private void LoadDropDown(UserSetupModel model)
        {
            model.Companies = GetCompanies();
            model.Businesses = GetBusinesses();
            model.Domains = GetDomains();
            model.Languages = GetLanguages();
        }

        #endregion

        #region DROPDOWN DATA

        private List<SelectListItem> GetCompanies()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query =
                    @"SELECT CompanyID, CompanyName
                      FROM CompanyInfo";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    list.Add(new SelectListItem
                    {
                        Value = dr["CompanyID"].ToString(),
                        Text = dr["CompanyName"].ToString()
                    });
                }
            }

            return list;
        }

        private List<SelectListItem> GetBusinesses()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query =
                    @"SELECT BusinessID, BusinessName
                      FROM Business_Setup";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    list.Add(new SelectListItem
                    {
                        Value = dr["BusinessID"].ToString(),
                        Text = dr["BusinessName"].ToString()
                    });
                }
            }

            return list;
        }

        private List<SelectListItem> GetDomains()
        {
            return new List<SelectListItem>
            {
                new SelectListItem
                {
                    Value = "1",
                    Text = "Admin"
                },

                new SelectListItem
                {
                    Value = "2",
                    Text = "Inventory"
                },

                new SelectListItem
                {
                    Value = "3",
                    Text = "Accounts"
                },

                new SelectListItem
                {
                    Value = "4",
                    Text = "Production"
                }
            };
        }

        private List<SelectListItem> GetLanguages()
        {
            return new List<SelectListItem>
            {
                new SelectListItem
                {
                    Value = "1",
                    Text = "English"
                },

                new SelectListItem
                {
                    Value = "2",
                    Text = "Bangla"
                }
            };
        }

        #endregion
    }
}