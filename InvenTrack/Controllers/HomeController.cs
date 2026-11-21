using System;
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
                    ErrorMessage = "Dashboard data could not be loaded: " + ex.Message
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
        [AllowAnonymous]
        public ActionResult Login(LoginViewModel user)
        {
            if (!ModelState.IsValid)
            {
                return View(user);
            }

            int userId = -1;
            string loginMessage = "Username and/or password is incorrect.";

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

        #region DASHBOARD DATA

        public GenaralStoreDashboard
            GetPendingRequisitionDashboard()
        {
            GenaralStoreDashboard dashboard =
                new GenaralStoreDashboard();

            List<GeneralStorePendingGRNDashboard>
                requisitionList =
                new List<GeneralStorePendingGRNDashboard>();

            using (SqlConnection con =
                new SqlConnection(SqlCon))
            {
                string query = @"

                SELECT

                    R.ID,
                    R.ReqNo,
                    R.ReqDate,
                    W.WarehouseName,
                    R.Remarks,
                    R.CreationDate

                FROM Requisition R

                LEFT JOIN Warehouse_Setup W
                    ON R.WarehouseID = W.ID

                WHERE R.Status = 'Pending'

                ORDER BY R.ID DESC";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    GeneralStorePendingGRNDashboard obj =
                        new GeneralStorePendingGRNDashboard();

                    obj.Id =
                        Convert.ToInt32(dr["ID"]);

                    obj.OrderNo =
                        dr["ReqNo"].ToString();

                    obj.Buyer =
                        dr["WarehouseName"]
                        .ToString();

                    obj.RequitionDate =
                        Convert.ToDateTime(
                            dr["ReqDate"]
                        );

                    obj.CreationDate =
                        Convert.ToDateTime(
                            dr["CreationDate"]
                        );

                    obj.Remarks =
                        dr["Remarks"].ToString();

                    requisitionList.Add(obj);
                }

                con.Close();
            }

            dashboard.pendingGRNList =
                requisitionList;

            dashboard.TotalNoOfGRN =
                requisitionList.Count;

            return dashboard;
        }

        #endregion

        #region PENDING REQUISITION DETAILS

        public ActionResult GRNDetailsGet()
        {
            GenaralStoreDashboard dashboard =
                new GenaralStoreDashboard();

            List<GeneralStorePendingGRNDashboardDetails>
                detailsList =
                new List<GeneralStorePendingGRNDashboardDetails>();

            using (SqlConnection con =
                new SqlConnection(SqlCon))
            {
                string query = @"

                SELECT

                    RD.ID,
                    RD.ReqID,
                    I.ItemName,
                    U.UnitName,
                    RD.Quantity,
                    R.ReqNo,
                    R.ReqDate,
                    W.WarehouseName

                FROM RequisitionDetail RD

                INNER JOIN Requisition R
                    ON RD.ReqID = R.ID

                INNER JOIN Item_Setup I
                    ON RD.ItemID = I.ID

                INNER JOIN Item_Unit U
                    ON RD.UnitID = U.ID

                LEFT JOIN Warehouse_Setup W
                    ON R.WarehouseID = W.ID

                WHERE R.Status = 'Pending'

                ORDER BY RD.ID DESC";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    GeneralStorePendingGRNDashboardDetails obj =
                        new GeneralStorePendingGRNDashboardDetails();

                    obj.RQDId =
                        Convert.ToInt32(dr["ID"]);

                    obj.ReqId =
                        Convert.ToInt32(dr["ReqID"]);

                    obj.OrderNo =
                        dr["ReqNo"].ToString();

                    obj.Buyer =
                        dr["WarehouseName"]
                        .ToString();

                    obj.ItemName =
                        dr["ItemName"]
                        .ToString();

                    obj.UnitName =
                        dr["UnitName"]
                        .ToString();

                    obj.Quantity =
                        Convert.ToDouble(
                            dr["Quantity"]
                        );

                    obj.CreationDate =
                        Convert.ToDateTime(
                            dr["ReqDate"]
                        );

                    detailsList.Add(obj);
                }

                con.Close();
            }

            dashboard.pendingGRNListDetails =
                detailsList;

            return View(
                "PendingRequisition",
                dashboard
            );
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