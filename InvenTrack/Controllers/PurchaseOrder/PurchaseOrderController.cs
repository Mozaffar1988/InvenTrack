using System;
using System.Globalization;
using InvenTrack.Extensions;
using InvenTrack.Services;
using System.Collections.Generic;
using System.Configuration;
using System.Data;
using System.Data.SqlClient;
using System.Linq;
using System.Text;
using System.Web.Mvc;
using System.Xml;

using InvenTrack.Models.PurchaseOrder;

namespace InvenTrack.Controllers
{
    public class PurchaseOrderController
        : BaseController
    {

        #region CREATE

        public ActionResult Create()
        {
            POCreateModel model =
                new POCreateModel();

            model.POMaster.PONo =
                GeneratePONo();

            model.POMaster.PODate =
                DateTime.Now;

            model.Suppliers =
                GetSuppliers();

            model.Currencies =
                GetCurrencies();

            model.PaymentTerms =
                GetPaymentTerms();

            model.PaymentModes =
                GetPaymentModes();

            model.POTypes =
                GetPOTypes();

            // same window as GetSelectedReqDetails: a requisition older than one month
            // with an open balance must still be orderable (the dashboard counts it)
            model.PODetails =
                GetPendingReqList(
                    DateTime.Now.AddYears(-5),
                    DateTime.Now
                );

            return View(
                "~/Views/PurchaseOrder/Create.cshtml",
                model
            );
        }

        #endregion

        #region GET PENDING REQ

        private List<PurchaseOrderDetail>
            GetPendingReqList(
                DateTime fromDate,
                DateTime toDate)
        {
            List<PurchaseOrderDetail> list =
                new List<PurchaseOrderDetail>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query = @"

                SELECT

                    RD.ID AS ReqDetailID,
                    RD.ReqID,
                    R.ReqNo,
                    R.ReqDate,
                    W.WarehouseName,

                    I.ItemName,
                    U.UnitName,

                    RD.ItemID,
                    RD.UnitID,

                    RD.Quantity AS ReqQty,

                    ISNULL(O.OrderedQty, 0) AS OrderedQty,

                    RD.Quantity - ISNULL(O.OrderedQty, 0) AS BalanceQty

                FROM RequisitionDetail RD

                INNER JOIN Requisition R
                    ON RD.ReqID = R.ID

                INNER JOIN Item_Setup I
                    ON RD.ItemID = I.ID

                INNER JOIN Item_Unit U
                    ON RD.UnitID = U.ID

                LEFT JOIN Warehouse_Setup W
                    ON R.WarehouseID = W.ID

                -- quantity already ordered; lines on rejected POs are free again
                OUTER APPLY
                (
                    SELECT SUM(POR.Utilization) AS OrderedQty
                    FROM PODetailRequisition POR
                    INNER JOIN PODetail PD ON PD.PODetailID = POR.PODetailID
                    INNER JOIN POMaster PM ON PM.POID = PD.POID
                    WHERE POR.ReqDetailID = RD.ID
                      AND ISNULL(PM.Status, '') <> 'Rejected'
                ) O

                WHERE

                R.ReqDate
                BETWEEN @FromDate AND @ToDate

                -- material requisitions (MR-...) are issued from store, not purchased
                AND ISNULL(R.ReqNo, '') NOT LIKE 'MR-%'

                AND RD.Quantity - ISNULL(O.OrderedQty, 0) > 0

                ORDER BY R.ID DESC";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                cmd.Parameters.AddWithValue(
                    "@FromDate",
                    fromDate
                );

                cmd.Parameters.AddWithValue(
                    "@ToDate",
                    toDate
                );

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    PurchaseOrderDetail obj =
                        new PurchaseOrderDetail();

                    obj.ReqDetailID =
                        Convert.ToInt64(
                            dr["ReqDetailID"]
                        );

                    obj.ReqID =
                        Convert.ToInt64(
                            dr["ReqID"]
                        );

                    obj.ReqNo =
                        dr["ReqNo"].ToString();

                    obj.ReqDate =
                        Convert.ToDateTime(
                            dr["ReqDate"]
                        );

                    obj.WarehouseName =
                        dr["WarehouseName"]
                        .ToString();

                    obj.ItemID =
                        Convert.ToInt32(
                            dr["ItemID"]
                        );

                    obj.ItemName =
                        dr["ItemName"]
                        .ToString();

                    obj.UnitID =
                        Convert.ToInt32(
                            dr["UnitID"]
                        );

                    obj.UnitName =
                        dr["UnitName"]
                        .ToString();

                    obj.ReqQty =
                        Convert.ToDecimal(
                            dr["ReqQty"]
                        );

                    obj.OrderedQty =
                        Convert.ToDecimal(
                            dr["OrderedQty"]
                        );

                    obj.BalanceQty =
                        Convert.ToDecimal(
                            dr["BalanceQty"]
                        );

                    obj.POQty =
                        obj.BalanceQty;

                    list.Add(obj);
                }

                con.Close();
            }

            return list;
        }

        #endregion

        #region SELECTED REQ

        private List<PurchaseOrderDetail>
            GetSelectedReqDetails(
                long[] selectedReqDetails)
        {
            List<PurchaseOrderDetail> allList =
                GetPendingReqList(
                    DateTime.Now.AddYears(-5),
                    DateTime.Now
                );

            return allList
                .Where(x =>
                    selectedReqDetails
                    .Contains(x.ReqDetailID)
                )
                .ToList();
        }

        #endregion

        #region DROPDOWNS

        private List<SelectListItem>
            GetSuppliers()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query = @"

                SELECT
                    SupplierID,
                    SupplierName

                FROM Supplier_Setup

                WHERE IsActive = 1";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    list.Add(
                        new SelectListItem
                        {
                            Value =
                                dr["SupplierID"]
                                .ToString(),

                            Text =
                                dr["SupplierName"]
                                .ToString()
                        }
                    );
                }
            }

            return list;
        }

        private List<SelectListItem>
            GetCurrencies()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query = @"

                SELECT
                    ID,
                    ShortName

                FROM tbl_Currency_Setup

                WHERE Status = 1";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    list.Add(
                        new SelectListItem
                        {
                            Value =
                                dr["ID"]
                                .ToString(),

                            Text =
                                dr["ShortName"]
                                .ToString()
                        }
                    );
                }
            }

            return list;
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public ActionResult POCreation(
    POCreateModel model,
    long[] selectedItems)
        {
            ModelState.Clear();

            if (model == null || model.PODetails == null)
            {
                TempData["msg"] =
                    "Please select at least one item.";

                return RedirectToAction("Create");
            }
            POCreateModel newModel =
                new POCreateModel();

            newModel.POMaster.PONo =
                GeneratePONo();

            newModel.POMaster.PODate =
                DateTime.Now;

            newModel.Suppliers =
                GetSuppliers();

            newModel.Currencies =
                GetCurrencies();

            newModel.PaymentTerms =
                GetPaymentTerms();

            newModel.PaymentModes =
                GetPaymentModes();

            newModel.POTypes =
                GetPOTypes();


            if (selectedItems != null)
            {
                foreach (long reqDetailId in selectedItems)
                {
                    var item =
                        model.PODetails.FirstOrDefault(
                            x => x.ReqDetailID == reqDetailId);

                    if (item != null &&
                        item.POQty > item.BalanceQty)
                    {
                        TempData["msg"] =
                            "Item : " + item.ItemName +
                            " | PO Qty (" + item.POQty +
                            ") cannot exceed Balance Qty (" +
                            item.BalanceQty + ")";

                        return RedirectToAction("Create");
                    }
                }
            }

            if (selectedItems == null ||
            selectedItems.Length == 0)
            {
                TempData["msg"] =
                    "Please select at least one item.";

                return RedirectToAction("Create");
            }

            if (selectedItems != null)
            {
                foreach (long reqDetailId
                    in selectedItems)
                {
                    PurchaseOrderDetail item =
                        model.PODetails
                        .FirstOrDefault(x =>
                            x.ReqDetailID ==
                            reqDetailId);

                    if (item != null)
                    {
                        newModel.PODetails
                            .Add(item);
                    }
                }
            }
           //ar t = newModel.PODetails[0].POQty;
          ModelState.Clear();
            return View(
                "~/Views/PurchaseOrder/POCreation.cshtml",
                newModel);
        }



        [HttpPost]
        [ValidateAntiForgeryToken]
        public ActionResult SavePO(
    POCreateModel model)
        {
            if (model == null || model.POMaster == null ||
                model.PODetails == null || model.PODetails.Count == 0)
            {
                TempData["msg"] =
                    "Please select at least one item.";

                return RedirectToAction("Create");
            }

            try
            {
                if (DateFormat.IsUnset(model.POMaster.PODate))
                {
                    model.POMaster.PODate = DateTime.Today;
                }

                // number is assigned when saving, so a re-submitted form gets a new one
                model.POMaster.PONo =
                    GeneratePONo();

                // supplier, quantities and the open requisition balance are
                // validated by SP_PO_Save (THROW 50001 -> shown to the user)
                string xmlData =
                    GenerateXML(
                        model.PODetails
                    );
                long poID = 0;
                using (SqlConnection con =
                    new SqlConnection(connectionString))
                {
                    SqlCommand cmd =
                        new SqlCommand(
                            "SP_PO_Save",
                            con
                        );


                    cmd.CommandType =
                        System.Data.CommandType
                        .StoredProcedure;

                    cmd.Parameters.AddWithValue(
                        "@PONo",
                        model.POMaster.PONo
                    );

                    cmd.Parameters.AddWithValue(
                        "@PODate",
                        model.POMaster.PODate
                    );

                    cmd.Parameters.AddWithValue(
                        "@SupplierID",
                        model.POMaster.SupplierID
                    );

                    cmd.Parameters.AddWithValue(
                        "@CurrencyID",
                        model.POMaster.CurrencyID
                    );

                    cmd.Parameters.AddWithValue(
                        "@PaymentTermID",
                        model.POMaster.PaymentTermID
                    );

                    cmd.Parameters.AddWithValue(
                        "@PaymentModeID",
                        model.POMaster.PaymentModeID
                    );

                    cmd.Parameters.AddWithValue(
                        "@POTypeID",
                        model.POMaster.POTypeID
                    );

                    cmd.Parameters.AddWithValue(
                        "@Remarks",
                        model.POMaster.Remarks
                        ?? ""
                    );

                    cmd.Parameters.AddWithValue(
                        "@CreatedBy",
                        UserID
                    );

                    cmd.Parameters.Add(
                        "@XmlData",
                        SqlDbType.Xml
                    ).Value = xmlData;

                    con.Open();

                    object result = cmd.ExecuteScalar();

                     poID = Convert.ToInt64(result);

                    con.Close();
                }

                /*
                TempData["SuccessMessage"] = "Purchase Order Saved Successfully";

                return RedirectToAction(
                    "Create"
                );
               */
                return RedirectToAction(
                "POSheet",
                new
                {
                    id = poID
                }); 

            }
            catch (Exception ex)
            {
                // show the form again with the message; the dropdown lists are not
                // posted back, so they must be loaded again (the view needs them)
                ModelState.AddModelError(
                    "",
                    ErrorHelper.Friendly(ex, "save the purchase order"));

                model.Suppliers = GetSuppliers();
                model.Currencies = GetCurrencies();
                model.PaymentTerms = GetPaymentTerms();
                model.PaymentModes = GetPaymentModes();
                model.POTypes = GetPOTypes();

                return View(
                    "~/Views/PurchaseOrder/POCreation.cshtml",
                    model
                );
            }
        }

        public ActionResult POSheet(long id)
        {
            POSheetModel model =
                new POSheetModel();

            XmlDocument doc =
                new XmlDocument();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(
                        "SP_PO_Sheet_Get",
                        con);

                cmd.CommandType =
                    CommandType.StoredProcedure;

                cmd.Parameters.AddWithValue(
                    "@POID",
                    id);

                con.Open();

                string xml =
                    Convert.ToString(
                        cmd.ExecuteScalar());

                con.Close();

                if (string.IsNullOrWhiteSpace(xml))
                {
                    return HttpNotFound("Purchase order not found.");
                }

                doc.LoadXml(xml);
            }

            XmlNode master =
                doc.SelectSingleNode(
                    "/Root/Master");

            model.POID =
                Convert.ToInt64(
                    master.Attr("POID"));

            model.PONO =
                master.Attr("PONO");

            model.CompanyName =
                master.Attr("Companyname");

            model.SupplierName =
                master.Attr("SupplierName");

            model.Currency =
                master.Attr("Currency");

            model.PaymentTerm =
                master.Attr("PaymentTerm");

            model.PaymentMode =
                master.Attr("PaymentMode");

            model.POType =
                master.Attr("POType");

            model.CreatedBy =
                master.Attr("CreatedBy");

            model.ApprovalName =
                master.Attr("ApprovalName");

            model.Remarks =
                master.Attr("Remarks");

            model.PODate =
                Convert.ToDateTime(
                    master.Attr("PODate"));
            model.CompanyAddress =
            master.Attr("CompanyAddress");

            model.SupplierAddress =
                master.Attr("SupplierAddress");

            foreach (
                XmlNode detail
                in master.SelectNodes("Detail"))
            {
                model.Details.Add(
                    new POSheetDetail
                    {
                        PODetailID =
                            Convert.ToInt64(
                                detail.Attr("PODetailID")),

                        ItemName =
                            detail.Attr("ItemName"),

                        Unit =
                            detail.Attr("Unit"),

                        POQty =
                            Convert.ToDecimal(
                                detail.Attr("POQty")),

                        Rate =
                            Convert.ToDecimal(
                                detail.Attr("Rate")),

                        Amount =
                            Convert.ToDecimal(
                                detail.Attr("Amount"))
                    });
            }

            return View(
                "~/Views/PurchaseOrder/POSheet.cshtml",
                model);
        }

        private string GenerateXML(
    List<PurchaseOrderDetail> list)
        {
            StringBuilder sb =
                new StringBuilder();

            sb.Append("<NewDataSet>");

            foreach (var item in list)
            {
                sb.Append("<Row>");

                sb.Append("<ReqID>"
                    + item.ReqID
                    + "</ReqID>");

                sb.Append("<ReqDetailID>"
                    + item.ReqDetailID
                    + "</ReqDetailID>");

                sb.Append("<ItemID>"
                    + item.ItemID
                    + "</ItemID>");

                sb.Append("<UnitID>"
                    + item.UnitID
                    + "</UnitID>");

                sb.Append("<POQty>"
                    + item.POQty.ToString(CultureInfo.InvariantCulture)
                    + "</POQty>");

                sb.Append("<Rate>"
                    + item.Rate.ToString(CultureInfo.InvariantCulture)
                    + "</Rate>");

                sb.Append("<Amount>"
                    + item.Amount.ToString(CultureInfo.InvariantCulture)
                    + "</Amount>");

                sb.Append("</Row>");
            }

            sb.Append("</NewDataSet>");

            return sb.ToString();
        }

        #region PREVIEW PO

        [HttpPost]
        public ActionResult PreviewPO(
            POCreateModel model,
            int[] selectedItems)
        {
            POCreateModel newModel =
                new POCreateModel();

            newModel.POMaster =
                model.POMaster;

            if (selectedItems != null)
            {
                foreach (int index in selectedItems)
                {
                    newModel.PODetails.Add(
                        model.PODetails[index]
                    );
                }
            }

            return View(
                "~/Views/PurchaseOrder/PreviewPO.cshtml",
                newModel
            );
        }

        #endregion
        private List<SelectListItem>
            GetPaymentTerms()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query = @"

                SELECT
                    PTID,
                    PTDescription

                FROM CMBL_PaymentTerm";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    list.Add(
                        new SelectListItem
                        {
                            Value =
                                dr["PTID"]
                                .ToString(),

                            Text =
                                dr["PTDescription"]
                                .ToString()
                        }
                    );
                }
            }

            return list;
        }

        private List<SelectListItem>
            GetPaymentModes()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query = @"

                SELECT
                    PMID,
                    PMDescription

                FROM CMBL_PaymentMode";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    list.Add(
                        new SelectListItem
                        {
                            Value =
                                dr["PMID"]
                                .ToString(),

                            Text =
                                dr["PMDescription"]
                                .ToString()
                        }
                    );
                }
            }

            return list;
        }

        private List<SelectListItem>
            GetPOTypes()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query = @"

                SELECT
                    PoTypeId,
                    Name

                FROM CMBL_POType";

                SqlCommand cmd =
                    new SqlCommand(query, con);

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    list.Add(
                        new SelectListItem
                        {
                            Value =
                                dr["PoTypeId"]
                                .ToString(),

                            Text =
                                dr["Name"]
                                .ToString()
                        }
                    );
                }
            }

            return list;
        }

        #endregion

        #region PO NO

        private string GeneratePONo()
        {
            return "PO-"
                + DateTime.Now
                .ToString("yyyyMMddHHmmss");
        }

        #endregion

        public ActionResult PendingPOApproval()
        {
            List<POPendingApproval> list =
                new List<POPendingApproval>();

            string xml = "";

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(
                        "USP_PO_PendingApproval",
                        con);

                cmd.CommandType =
                    CommandType.StoredProcedure;

                // int from the session helper: 0 (= all companies) when the user has none
                cmd.Parameters.AddWithValue(
                    "@CompanyID",
                    CompanyID);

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
                return View(list);

            XmlDocument doc =
                new XmlDocument();

            doc.LoadXml(xml);

            foreach (
                XmlNode node
                in doc.SelectNodes("/Root/PO"))
            {
                list.Add(
                    new POPendingApproval
                    {
                        POID =
                            Convert.ToInt64(
                                node.Attr("POID")),

                        PONo =
                            node.Attr("PONo"),

                        SupplierName =
                            node.Attr("SupplierName"),

                        TotalAmount =
                            Convert.ToDecimal(
                                node.Attr("TotalAmount")),

                        PODate =
                            Convert.ToDateTime(
                                node.Attr("PODate")),

                        CreationDate =
                            Convert.ToDateTime(
                                node.Attr("CreationDate")),

                        CreatedBy =
                            node.Attr("CreatedBy")
                    });
            }

            return View(list);
        }

        /// <summary>
        /// Approves or rejects the selected POs. Only Pending POs change
        /// (USP_PO_UpdateStatus); returns { ok, message } for the page.
        /// </summary>
        [HttpPost]
        [ValidateJsonAntiForgeryToken]
        public JsonResult UpdatePOStatus(
     POApprovalRequest request)
        {
            if (request == null ||
                request.Items == null ||
                request.Items.Count == 0)
            {
                return Json(new { ok = false, message = "Please select at least one PO." });
            }

            if (request.Status != "Approved" &&
                request.Status != "Rejected")
            {
                return Json(new { ok = false, message = "Invalid status." });
            }

            int updated = 0;

            try
            {
                using (SqlConnection con =
                    new SqlConnection(connectionString))
                {
                    con.Open();

                    foreach (var item
                        in request.Items)
                    {
                        using (SqlCommand cmd =
                            new SqlCommand(
                                "USP_PO_UpdateStatus",
                                con))
                        {
                            cmd.CommandType =
                                CommandType.StoredProcedure;

                            cmd.Parameters.AddWithValue(
                                "@POID",
                                item.POID);

                            cmd.Parameters.AddWithValue(
                                "@Status",
                                request.Status);

                            cmd.Parameters.AddWithValue(
                                "@ApprovedBy",
                                UserID);

                            cmd.Parameters.AddWithValue(
                                "@Remarks",
                                item.Remarks ?? "");

                            updated +=
                                Convert.ToInt32(
                                    cmd.ExecuteScalar());
                        }
                    }
                }
            }
            catch (Exception ex)
            {
                return Json(new
                {
                    ok = false,
                    message = ErrorHelper.Friendly(ex, "update the PO status")
                });
            }

            int skipped =
                request.Items.Count - updated;

            string message =
                updated + " PO(s) " +
                request.Status.ToLowerInvariant() + ".";

            if (skipped > 0)
            {
                message +=
                    " " + skipped +
                    " PO(s) were skipped because they are no longer pending.";
            }

            return Json(new { ok = updated > 0, message = message });
        }

        private List<SelectListItem> GetCompanies()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query =
                    @"SELECT
                CompanyID,
                CompanyName
              FROM Company_Setup
              ORDER BY CompanyName";

                SqlCommand cmd =
                    new SqlCommand(
                        query,
                        con);

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    list.Add(
                        new SelectListItem
                        {
                            Value =
                                dr["CompanyID"]
                                .ToString(),

                            Text =
                                dr["CompanyName"]
                                .ToString()
                        });
                }

                con.Close();
            }

            return list;
        }

      

    }

}