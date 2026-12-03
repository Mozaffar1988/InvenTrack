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
    public class ItemSetupController : BaseController
    {

        #region CREATE

        public ActionResult Create()
        {
            ItemSetupModel model =
                new ItemSetupModel();

            LoadDropDown(model);

            return View(
                "~/Views/CoreSetup/ItemSetup/Create.cshtml",
                model
            );
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public ActionResult Create(
            ItemSetupModel model)
        {
            try
            {
                UserInputException.Required(model.ItemSetup.ItemCode, "Item code");
                UserInputException.Required(model.ItemSetup.ItemName, "Item name");
                UserInputException.Selected(model.ItemSetup.CategoryID, "a category");
                UserInputException.Selected(model.ItemSetup.UnitID, "a unit");

                if (model.ItemSetup.OpeningStock < 0)
                    throw new UserInputException("Opening stock cannot be negative.");

                if (model.ItemSetup.OpeningStock > 0 &&
                    model.ItemSetup.OpeningWarehouseID <= 0)
                    throw new UserInputException("Please select the warehouse for the opening stock.");

                SaveItem(model.ItemSetup);

                TempData.Put("ResponseMessage",
                    new ResponseModel
                    {
                        Message =
                            "Item Saved Successfully",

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
                        Message = ErrorHelper.Friendly(ex, "save"),

                        Type = ResponseTypes.Error
                    });

                LoadDropDown(model);

                return View(
                    "~/Views/CoreSetup/ItemSetup/Create.cshtml",
                    model
                );
            }
        }

        #endregion

        #region SAVE ITEM

        private void SaveItem(
            ItemSetup item)
        {
            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                // Item_Setup.OpeningStock stays 0: the opening quantity is posted to the
                // stock ledger (DocumentTypeID 26) so stock, issue and reports all see it.
                string query = @"

                SET XACT_ABORT ON;

                IF EXISTS (SELECT 1 FROM Item_Setup WHERE ItemCode = @ItemCode)
                    THROW 50001, 'This item code already exists.', 1;

                BEGIN TRAN;

                DECLARE @ItemID int;

                INSERT INTO Item_Setup
                (
                    ItemCode,
                    ItemName,
                    CategoryID,
                    UnitID,
                    OpeningStock,
                    ReOrderLevel,
                    StockType,
                    Remarks,
                    Status,
                    CreationDate,
                    CreatedBy
                )

                VALUES
                (
                    @ItemCode,
                    @ItemName,
                    @CategoryID,
                    @UnitID,
                    0,
                    @ReOrderLevel,
                    @StockType,
                    @Remarks,
                    @Status,
                    GETDATE(),
                    @CreatedBy
                );

                SET @ItemID = SCOPE_IDENTITY();

                IF @OpeningStock > 0
                    INSERT INTO StockTransaction
                        (DocumentTypeID, DocumentNo, TransactionDate, DocumentDate, ItemID, UnitID,
                         WarehouseID, Rate, TransactionQty, Status, CompanyID, BusinessID, CreatedBy, CreationDate)
                    VALUES
                        (26, @ItemID, GETDATE(), GETDATE(), @ItemID, @UnitID,
                         @WarehouseID, 0, @OpeningStock, 1, @CompanyID, @BusinessID, @CreatedBy, GETDATE());

                COMMIT;";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                cmd.Parameters.AddWithValue(
                    "@ItemCode",
                    item.ItemCode
                );

                cmd.Parameters.AddWithValue(
                    "@ItemName",
                    item.ItemName
                );

                cmd.Parameters.AddWithValue(
                    "@CategoryID",
                    item.CategoryID
                );

                cmd.Parameters.AddWithValue(
                    "@UnitID",
                    item.UnitID
                );

                cmd.Parameters.AddWithValue(
                    "@OpeningStock",
                    item.OpeningStock
                );

                cmd.Parameters.AddWithValue(
                    "@ReOrderLevel",
                    item.ReOrderLevel
                );

                cmd.Parameters.AddWithValue(
                    "@StockType",
                    item.StockType ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@Remarks",
                    item.Remarks ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@Status",
                    item.Status
                );

                cmd.Parameters.AddWithValue(
                    "@CreatedBy",
                    Session["UserID"] ?? 1
                );

                cmd.Parameters.AddWithValue(
                    "@WarehouseID",
                    item.OpeningWarehouseID > 0
                        ? (object)item.OpeningWarehouseID
                        : DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@CompanyID",
                    CompanyID
                );

                cmd.Parameters.AddWithValue(
                    "@BusinessID",
                    BusinessID
                );

                con.Open();

                cmd.ExecuteNonQuery();

                con.Close();
            }
        }

        #endregion

        #region LOAD DROPDOWN

        private void LoadDropDown(
            ItemSetupModel model)
        {
            model.Categories =
                GetCategories();

            model.Units =
                GetUnits();

            model.Warehouses =
                GetWarehouses();
        }

        private List<SelectListItem>
            GetWarehouses()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(
                        @"SELECT ID, WarehouseName
                          FROM Warehouse_Setup
                          WHERE ISNULL(Status, 1) = 1
                          ORDER BY WarehouseName",
                        con);

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    list.Add(new SelectListItem
                    {
                        Value = dr["ID"].ToString(),
                        Text = dr["WarehouseName"].ToString()
                    });
                }
            }

            return list;
        }

        #endregion

        #region CATEGORY

        private List<SelectListItem>
            GetCategories()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query =
                    @"SELECT ID, CategoryName
                      FROM Item_Category
                      WHERE Status = 1";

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
                            dr["ID"].ToString(),

                        Text =
                            dr["CategoryName"].ToString()
                    });
                }
            }

            return list;
        }

        #endregion

        #region UNIT

        private List<SelectListItem>
            GetUnits()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query =
                    @"SELECT ID, UnitName
                      FROM Item_Unit";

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
                            dr["ID"].ToString(),

                        Text =
                            dr["UnitName"].ToString()
                    });
                }
            }

            return list;
        }

        #endregion
    }
}