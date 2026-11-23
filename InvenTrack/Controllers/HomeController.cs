using System;
using InvenTrack.Extensions;
using InvenTrack.Services;
using System.Collections.Generic;
using System.Configuration;
using System.Data.SqlClient;
using System.Web.Mvc;
using InvenTrack.Models;
using InvenTrack.Models.Dashboard;

namespace InvenTrack.Controllers
{
    public class HomeController : Controller
    {
        string SqlCon =
            ConfigurationManager
            .ConnectionStrings["InvenTrackConnection"]
            .ConnectionString;

        #region DASHBOARD

        public ActionResult DashboardV1(DateTime? fromDate, DateTime? toDate)
        {
            if (Session["UserID"] == null)
            {
                return RedirectToAction("Login", "Home");
            }

            long companyId;
            long.TryParse(Convert.ToString(Session["CompanyID"]), out companyId);

            if (fromDate.HasValue && toDate.HasValue && fromDate > toDate)
            {
                DateTime swap = fromDate.Value;
                fromDate = toDate;
                toDate = swap;
            }

            DashboardViewModel model;

            try
            {
                model = new DashboardRepository(SqlCon)
                    .Load(companyId, fromDate, toDate);
            }
            catch (Exception ex)
            {
                model = new DashboardViewModel
                {
                    FromDate = fromDate ?? new DateTime(DateTime.Today.Year, 1, 1),
                    ToDate = toDate ?? DateTime.Today,
                    ErrorMessage = ErrorHelper.Friendly(ex, "load the dashboard")
                };
            }

            model.UserFullName = Convert.ToString(Session["FullName"]);

            return View(model);
        }

        #endregion

        #region LOGIN

        public ActionResult Login()
        {
            return View();
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public ActionResult Login(LoginViewModel user)
        {
            if (!ModelState.IsValid)
            {
                return View(user);
            }

            int userId = -1;
            string loginMessage = "Username and/or password is incorrect.";

            try
            {
            using (SqlConnection con =
                new SqlConnection(SqlCon))
            {
                using (SqlCommand cmd =
                    new SqlCommand(
                        "Login_ValidateUser",
                        con))
                {
                    cmd.CommandType =
                        System.Data.CommandType
                        .StoredProcedure;

                    cmd.Parameters.AddWithValue(
                        "@Username",
                        user.Username
                    );

                    cmd.Parameters.AddWithValue(
                        "@Password",
                        user.Password
                    );

                    con.Open();

                    SqlDataReader dr =
                        cmd.ExecuteReader();

                    if (dr.Read())
                    {
                        userId =
                            Convert.ToInt32(
                                dr["StatusCode"]
                            );

                        if (userId == 1)
                        {
                            Session["UserID"] =
                                dr["ID"].ToString();

                            Session["UserName"] =
                                dr["UserName"]
                                .ToString();

                            Session["FullName"] =
                                dr["FullName"]
                                .ToString();

                            Session["CompanyID"] =
                                dr["CompanyID"]
                                .ToString();

                            Session["BusinessID"] =
                                dr["BusinessID"]
                                .ToString();

                            Session["DomainID"] =
                                dr["DomainID"]
                                .ToString();

                            Session["RoleID"] =
                                dr["RoleID"]
                                .ToString();

                            Session["RoleName"] =
                                dr["RoleName"]
                                .ToString();
                        }
                        else if (userId != -1)
                        {
                            // blocked, inactive or login not allowed
                            loginMessage =
                                Convert.ToString(dr["Message"]);
                        }
                    }

                    con.Close();
                }
            }
            }
            catch (SqlException ex)
            {
                // database down / wrong connection string: say so instead of an error page
                userId = -1;
                loginMessage = ErrorHelper.Friendly(ex, "sign in");
            }

            if (userId == 1)
            {
                return RedirectToAction(
                    "DashboardV1",
                    "Home"
                );
            }

            ModelState.AddModelError(
                "",
                loginMessage
            );

            return View(user);
        }

        #endregion


        public ActionResult Logout()
        {
            Session.Clear();

            Session.Abandon();

            return RedirectToAction(
                "Login",
                "Home");
        }
    }
}