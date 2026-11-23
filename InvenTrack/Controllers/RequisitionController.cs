using System;
using InvenTrack.Services;
using System.Collections.Generic;
using System.Configuration;
using System.Data.SqlClient;
using System.Web.Mvc;
using InvenTrack.Models;
using InvenTrack.Extensions;
using System.Data;
using System.Xml;

namespace InvenTrack.Controllers
{
    public class RequisitionController : BaseController
    {

        #region CREATE

        public ActionResult Requisition()
        {
            RequisitionCreationModel model =
                new RequisitionCreationModel();

            model.Warehouses =
                GetWarehouses();

            model.Items =
                GetItems();

            model.Units =
                GetUnits();

            model.RequisitionCreation.ReqNo =
                GenerateReqNo();

            return View(
                "~/Views/Requisition/Requisition.cshtml",
                model
            );
        }
        /*
                [HttpPost]
                [ValidateAntiForgeryToken]
                public ActionResult Requisition(
                    RequisitionCreationModel model)
                {
                    try
                    {
                        long requisitionId =
                            SaveRequisition(
                                model.RequisitionCreation
                            );

                        SaveRequisitionDetails(
                            requisitionId,
                            model.RequisitionCreationDetailsList
                        );

                        TempData.Put(
                            "ResponseMessage",

                            new ResponseModel
                            {
                                Message =
                                    "Requisition Saved Successfully",

                                Type =
                                    ResponseTypes.Success
                            });

                        return RedirectToAction(
                            "Requisition"
                        );
                    }
                    catch (Exception ex)
                    {
                        TempData.Put(
                            "ResponseMessage",

                            new ResponseModel
                            {
                                Message = ex.Message,

                                Type =
                                    ResponseTypes.Error
                            });

                        model.Warehouses =
                            GetWarehouses();

                        model.Items =
                            GetItems();

                        model.Units =
                            GetUnits();

                        return View(
                            "~/Views/Requisition/Requisition.cshtml",
                            model
                        );
                    }
                }
        */

        [HttpPost]
        [ValidateAntiForgeryToken]
        public ActionResult Requisition(
    RequisitionCreationModel model)
        {
            try
            {
                // Warehouse Validation

                if (model.RequisitionCreation.WarehouseID <= 0)
                {
                    TempData.Put(
                        "ResponseMessage",

                        new ResponseModel
                        {
                            Message =
                                "Please select warehouse.",

                            Type =
                                ResponseTypes.Error
                        });

                    model.Warehouses =
                        GetWarehouses();

                    model.Items =
                        GetItems();

                    model.Units =
                        GetUnits();

                    return View(
                        "~/Views/Requisition/Requisition.cshtml",
                        model
                    );
                }

                // Detail Validation

                if (model.RequisitionCreationDetailsList == null ||
                    model.RequisitionCreationDetailsList.Count == 0)
                {
                    TempData.Put(
                        "ResponseMessage",

                        new ResponseModel
                        {
                            Message =
                                "Please add at least one item.",

                            Type =
                                ResponseTypes.Error
                        });

                    model.Warehouses =
                        GetWarehouses();

                    model.Items =
                        GetItems();

                    model.Units =
                        GetUnits();

                    return View(
                        "~/Views/Requisition/Requisition.cshtml",
                        model
                    );
                }

                foreach (var item in model.RequisitionCreationDetailsList)
                {
                    if (item.ItemID <= 0)
                    {
                        TempData.Put(
                            "ResponseMessage",

                            new ResponseModel
                            {
                                Message =
                                    "Please select item.",

                                Type =
                                    ResponseTypes.Error
                            });

                        model.Warehouses =
                            GetWarehouses();

                        model.Items =
                            GetItems();

                        model.Units =
                            GetUnits();

                        return View(
                            "~/Views/Requisition/Requisition.cshtml",
                            model
                        );
                    }

                    if (item.UnitID <= 0)
                    {
                        TempData.Put(
                            "ResponseMessage",

                            new ResponseModel
                            {
                                Message =
                                    "Please select unit.",

                                Type =
                                    ResponseTypes.Error
                            });

                        model.Warehouses =
                            GetWarehouses();

                        model.Items =
                            GetItems();

                        model.Units =
                            GetUnits();

                        return View(
                            "~/Views/Requisition/Requisition.cshtml",
                            model
                        );
                    }

                    if (item.Quantity <= 0)
                    {
                        TempData.Put(
                            "ResponseMessage",

                            new ResponseModel
                            {
                                Message =
                                    "Quantity must be greater than zero.",

                                Type =
                                    ResponseTypes.Error
                            });

                        model.Warehouses =
                            GetWarehouses();

                        model.Items =
                            GetItems();

                        model.Units =
                            GetUnits();

                        return View(
                            "~/Views/Requisition/Requisition.cshtml",
                            model
                        );
                    }
                }

                if (DateFormat.IsUnset(model.RequisitionCreation.ReqDate))
                {
                    model.RequisitionCreation.ReqDate = DateTime.Today;
                }

                // number is assigned when saving (a form opened earlier or re-submitted
                // with the Back button must not reuse an old number)
                model.RequisitionCreation.ReqNo =
                    GenerateReqNo();

                // header and lines are saved together: either all or nothing
                long requisitionId;

                using (SqlConnection con =
                    new SqlConnection(connectionString))
                {
                    con.Open();

                    using (SqlTransaction tran =
                        con.BeginTransaction())
                    {
                        requisitionId =
                            SaveRequisition(
                                con,
                                tran,
                                model.RequisitionCreation
                            );

                        SaveRequisitionDetails(
                            con,
                            tran,
                            requisitionId,
                            model.RequisitionCreationDetailsList
                        );

                        tran.Commit();
                    }
                }

                return RedirectToAction(
                "RequisitionSheet",
                new
                {
                    id = requisitionId
                });
            }
            catch (Exception ex)
            {
                TempData.Put(
                    "ResponseMessage",

                    new ResponseModel
                    {
                        Message =
                            ErrorHelper.Friendly(ex, "save the requisition"),

                        Type =
                            ResponseTypes.Error
                    });

                model.Warehouses =
                    GetWarehouses();

                model.Items =
                    GetItems();

                model.Units =
                    GetUnits();

                return View(
                    "~/Views/Requisition/Requisition.cshtml",
                    model
                );
            }
        }
        #endregion

        #region SAVE MASTER

        private long SaveRequisition(
            SqlConnection con,
            SqlTransaction tran,
            Requisition requisition)
        {
            {
                string query = @"

                INSERT INTO Requisition
                (
                    ReqNo,
                    ReqDate,
                    WarehouseID,
                    Remarks,
                    Status,
                    CreationDate,
                    CreatedBy
                )

                OUTPUT INSERTED.ID

                VALUES
                (
                    @ReqNo,
                    @ReqDate,
                    @WarehouseID,
                    @Remarks,
                    @Status,
                    GETDATE(),
                    @CreatedBy
                )";

                SqlCommand cmd =
                    new SqlCommand(query, con, tran);

                cmd.Parameters.AddWithValue(
                    "@ReqNo",
                    requisition.ReqNo
                );

                cmd.Parameters.AddWithValue(
                    "@ReqDate",
                    requisition.ReqDate
                );

                cmd.Parameters.AddWithValue(
                    "@WarehouseID",
                    requisition.WarehouseID
                );

                cmd.Parameters.AddWithValue(
                    "@Remarks",
                    requisition.Remarks ??
                    (object)DBNull.Value
                );

                cmd.Parameters.AddWithValue(
                    "@Status",
                    requisition.Status ?? "Pending"
                );

                cmd.Parameters.AddWithValue(
                    "@CreatedBy",
                    UserID
                );

                object result =
                    cmd.ExecuteScalar();

                return Convert.ToInt64(result);
            }
        }

        #endregion

        #region SAVE DETAIL

        private void SaveRequisitionDetails(
            SqlConnection con,
            SqlTransaction tran,
            long requisitionId,
            List<RequisitionDetail> details)
        {
            {
                string query = @"

                INSERT INTO RequisitionDetail
                (
                    ReqID,
                    ItemID,
                    UnitID,
                    Quantity,
                    Remarks
                )

                VALUES
                (
                    @ReqID,
                    @ItemID,
                    @UnitID,
                    @Quantity,
                    @Remarks
                )";

                SqlCommand cmd =
                    new SqlCommand(query, con, tran);

                foreach (var detail in details)
                {
                    cmd.Parameters.Clear();

                    cmd.Parameters.AddWithValue(
                        "@ReqID",
                        requisitionId
                    );

                    cmd.Parameters.AddWithValue(
                        "@ItemID",
                        detail.ItemID
                    );

                    cmd.Parameters.AddWithValue(
                        "@UnitID",
                        detail.UnitID
                    );

                    cmd.Parameters.AddWithValue(
                        "@Quantity",
                        detail.Quantity
                    );

                    cmd.Parameters.AddWithValue(
                        "@Remarks",
                        detail.Remarks ??
                        (object)DBNull.Value
                    );

                    cmd.ExecuteNonQuery();
                }
            }
        }

        #endregion

        #region DROPDOWN

        private List<SelectListItem>
            GetWarehouses()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query =
                    @"SELECT ID, WarehouseName
                      FROM Warehouse_Setup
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
                            dr["WarehouseName"]
                            .ToString()
                    });
                }
            }

            return list;
        }

        private List<SelectListItem>
            GetItems()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query =
                    @"SELECT ID, ItemName
                      FROM Item_Setup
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
                            dr["ItemName"]
                            .ToString()
                    });
                }
            }

            return list;
        }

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
                            dr["UnitName"]
                            .ToString()
                    });
                }
            }

            return list;
        }

        #endregion

        #region REQ NO

        private string GenerateReqNo()
        {
            return "REQ-"
                + DateTime.Now
                .ToString("yyyyMMddHHmmss");
        }

        #endregion

        public ActionResult RequisitionSheet(
    long id)
        {
            RequisitionSheetModel model =
                new RequisitionSheetModel();

            string xml = "";

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(
                        "SP_Requisition_Sheet_Get",
                        con);

                cmd.CommandType =
                    CommandType.StoredProcedure;

                cmd.Parameters.AddWithValue(
                    "@ReqID",
                    id);

                con.Open();

                XmlReader reader =
                    cmd.ExecuteXmlReader();

                while (reader.Read())
                {
                    xml +=
                        reader.ReadOuterXml();
                }

                con.Close();
            }

            if (string.IsNullOrWhiteSpace(xml))
            {
                return HttpNotFound("Requisition not found.");
            }

            XmlDocument doc =
                new XmlDocument();

            doc.LoadXml(xml);

            XmlNode master =
                doc.SelectSingleNode(
                    "/Root/Master");

            model.ReqID =
                Convert.ToInt64(
                    master.Attr("ReqID"));

            model.ReqNo =
                master.Attr("ReqNo");

            model.CompanyName =
                master.Attr("CompanyName");

            model.CompanyAddress =
                master.Attr("CompanyAddress");

            model.WarehouseName =
                master.Attr("WarehouseName");

            model.Remarks =
                master.Attr("Remarks");

            model.CreatedBy =
                master.Attr("CreatedBy");

            model.ReqDate =
                Convert.ToDateTime(
                    master.Attr("ReqDate"));

            model.CreationDate =
                Convert.ToDateTime(
                    master.Attr("CreationDate"));

            foreach (
                XmlNode detail
                in master.SelectNodes("Detail"))
            {
                model.Details.Add(
                    new RequisitionSheetDetail
                    {
                        ReqDetailID =
                            Convert.ToInt64(
                                detail.Attr("ReqDetailID")),

                        ItemName =
                            detail.Attr("ItemName"),

                        Unit =
                            detail.Attr("Unit"),

                        Quantity =
                            Convert.ToDecimal(
                                detail.Attr("Quantity")),

                        Remarks =
                            detail.Attributes["Remarks"] == null
                            ? ""
                            : detail.Attr("Remarks")
                    });
            }

            return View(
                "~/Views/Requisition/RequisitionSheet.cshtml",
                model);
        }
    }


}