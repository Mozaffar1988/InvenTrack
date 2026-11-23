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
                string query = @"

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
                    @OpeningStock,
                    @ReOrderLevel,
                    @StockType,
                    @Remarks,
                    @Status,
                    GETDATE(),
                    @CreatedBy
                )";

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