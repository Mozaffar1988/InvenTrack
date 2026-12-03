using System;
using InvenTrack.Services;
using System.Collections.Generic;
using System.Configuration;
using System.Data.SqlClient;
using System.Web.Mvc;
using InvenTrack.Models;
using InvenTrack.Models.CoreSetup;
using InvenTrack.Extensions;

namespace InvenTrack.Controllers
{
    public class SupplierSetupController : BaseController
    {

        #region CREATE

        public ActionResult Create()
        {
            SupplierSetupModel model =
                new SupplierSetupModel();

            LoadDropDown(model);

            return View(
                "~/Views/CoreSetup/SupplierSetup/Create.cshtml",
                model
            );
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public ActionResult Create(SupplierSetupModel model)
        {
            try
            {
                UserInputException.Required(model.SupplierSetup.SupplierName, "Supplier name");

                SaveSupplier(model.SupplierSetup);

                TempData.Put("ResponseMessage",
                    new ResponseModel
                    {
                        Message = "Supplier Saved Successfully",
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

                return View(
                    "~/Views/CoreSetup/SupplierSetup/Create.cshtml",
                    model
                );
            }
        }

        #endregion

        #region SAVE

        private void SaveSupplier(PurchaseOrderModel supplier)
        {
            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query = @"

                INSERT INTO Supplier_Setup
                (
                    SupplierCode,
                    SupplierName,
                    ContactPerson,
                    MobileNo,
                    EmailAddress,
                    Address,
                    CompanyID,
                    APHeadID,
                    CreditLimit,
                    OpeningBalance,
                    IsActive,
                    CreationDate,
                    CreatedBy
                )

                VALUES
                (
                    @SupplierCode,
                    @SupplierName,
                    @ContactPerson,
                    @MobileNo,
                    @EmailAddress,
                    @Address,
                    @CompanyID,
                    @APHeadID,
                    @CreditLimit,
                    @OpeningBalance,
                    @IsActive,
                    GETDATE(),
                    @CreatedBy
                )";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                cmd.Parameters.AddWithValue(
                    "@SupplierCode",
                    // optional field: a blank code used to make the insert fail
                    supplier.SupplierCode ?? (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@SupplierName",
                    supplier.SupplierName
                );

                cmd.Parameters.AddWithValue(
                    "@ContactPerson",
                    supplier.ContactPerson ?? (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@MobileNo",
                    supplier.MobileNo ?? (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@EmailAddress",
                    supplier.EmailAddress ?? (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@Address",
                    supplier.Address ?? (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@CompanyID",
                    supplier.CompanyID ?? (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@APHeadID",
                    supplier.APHeadID ?? (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@CreditLimit",
                    supplier.CreditLimit
                );

                cmd.Parameters.AddWithValue(
                    "@OpeningBalance",
                    supplier.OpeningBalance
                );

                cmd.Parameters.AddWithValue(
                    "@IsActive",
                    supplier.IsActive
                );

                cmd.Parameters.AddWithValue(
                    "@CreatedBy",
                    Session["UserID"] ?? 1
                );

                con.Open();

                cmd.ExecuteNonQuery();

                con.Close();
            }
        }

        #endregion

        #region LOAD DROPDOWN

        private void LoadDropDown(
            SupplierSetupModel model)
        {
            model.Companies = GetCompanies();

            model.APHeads = GetAPHeads();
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
                      FROM Company_Setup
                      WHERE IsActive = 1";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    list.Add(new SelectListItem
                    {
                        Value =
                            dr["CompanyID"].ToString(),

                        Text =
                            dr["CompanyName"].ToString()
                    });
                }
            }

            return list;
        }

        private List<SelectListItem> GetAPHeads()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query =
                    @"SELECT HeadID, HeadName
                      FROM ACC_Head
                      WHERE IsActive = 1
                      AND HeadType = 'Liability'";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    list.Add(new SelectListItem
                    {
                        Value =
                            dr["HeadID"].ToString(),

                        Text =
                            dr["HeadName"].ToString()
                    });
                }
            }

            return list;
        }

        #endregion
    }
}