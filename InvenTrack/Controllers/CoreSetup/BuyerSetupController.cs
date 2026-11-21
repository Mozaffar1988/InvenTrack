using System;
using System.Configuration;
using System.Data.SqlClient;
using System.Web.Mvc;
using InvenTrack.Models;
using InvenTrack.Models.CoreSetup;
using InvenTrack.Extensions;

namespace InvenTrack.Controllers
{
    public class BuyerSetupController : BaseController
    {
        string connectionString =
            ConfigurationManager
            .ConnectionStrings["InvenTrackConnection"]
            .ConnectionString;

        #region CREATE

        public ActionResult Create()
        {
            BuyerSetupModel model =
                new BuyerSetupModel();

            model.BuyerSetup.Status = 1;

            return View(
                "~/Views/CoreSetup/BuyerSetup/Create.cshtml",
                model
            );
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public ActionResult Create(
            BuyerSetupModel model)
        {
            try
            {
                SaveBuyer(model.BuyerSetup);

                TempData.Put("ResponseMessage",
                    new ResponseModel
                    {
                        Message =
                            "Buyer Saved Successfully",

                        Type =
                            ResponseTypes.Success
                    });

                return RedirectToAction("Create");
            }
            catch (Exception ex)
            {
                TempData.Put("ResponseMessage",
                    new ResponseModel
                    {
                        Message = ex.Message,

                        Type = ResponseTypes.Error
                    });

                return View(
                    "~/Views/CoreSetup/BuyerSetup/Create.cshtml",
                    model
                );
            }
        }

        #endregion

        #region SAVE BUYER

        private void SaveBuyer(
            BuyerSetup buyer)
        {
            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query = @"

                INSERT INTO Buyer_Setup
                (
                    Description,
                    ContactPerson,
                    Country,
                    Address,
                    TelNo,
                    Telno2,
                    Fax,
                    InspectingAgent,
                    Email,
                    Prefix,
                    Status,
                    LabDipApproval,
                    CompanyAssoc,
                    HeadUser,
                    CreationDate,
                    OrderUnlock,
                    IsShow
                )

                VALUES
                (
                    @Description,
                    @ContactPerson,
                    @Country,
                    @Address,
                    @TelNo,
                    @Telno2,
                    @Fax,
                    @InspectingAgent,
                    @Email,
                    @Prefix,
                    @Status,
                    @LabDipApproval,
                    @CompanyAssoc,
                    @HeadUser,
                    GETDATE(),
                    @OrderUnlock,
                    @IsShow
                )";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                cmd.Parameters.AddWithValue(
                    "@Description",
                    buyer.Description
                );

                cmd.Parameters.AddWithValue(
                    "@ContactPerson",
                    buyer.ContactPerson ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@Country",
                    buyer.Country ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@Address",
                    buyer.Address ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@TelNo",
                    buyer.TelNo ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@Telno2",
                    buyer.Telno2 ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@Fax",
                    buyer.Fax ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@InspectingAgent",
                    buyer.InspectingAgent ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@Email",
                    buyer.Email ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@Prefix",
                    buyer.Prefix ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@Status",
                    buyer.Status
                );

                cmd.Parameters.AddWithValue(
                    "@LabDipApproval",
                    buyer.LabDipApproval ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@CompanyAssoc",
                    buyer.CompanyAssoc ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@HeadUser",
                    buyer.HeadUser ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@OrderUnlock",
                    buyer.OrderUnlock ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@IsShow",
                    buyer.IsShow ?? 1
                );

                con.Open();

                cmd.ExecuteNonQuery();

                con.Close();
            }
        }

        #endregion
    }
}