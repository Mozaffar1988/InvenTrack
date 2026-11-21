using System;
using System.Collections.Generic;
using System.Configuration;
using System.Data;
using System.Data.SqlClient;
using System.Linq;
using System.Text;
using System.Web.Mvc;
using System.Xml;
using System.Data;

using InvenTrack.Models.PurchaseOrder;

namespace InvenTrack.Controllers
{
    public class PurchaseOrderController
        : BaseController
    {
        string connectionString =
            ConfigurationManager
            .ConnectionStrings["InvenTrackConnection"]
            .ConnectionString;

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

            model.PODetails =
                GetPendingReqList(
                    DateTime.Now.AddMonths(-1),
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
        public ActionResult POCreation(
    POCreateModel model,
    long[] selectedItems)
        {
            ModelState.Clear();
            foreach (var item in model.PODetails)
            {
                System.Diagnostics.Debug.WriteLine(
                    item.ItemName +
                    " Qty=" +
                    item.POQty +
                    " ReqDetailID=" +
                    item.ReqDetailID);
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
        public ActionResult SavePO(
    POCreateModel model)
        {
            try
            {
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
                        Session["UserID"] ?? 1
                    );

                    cmd.Parameters.AddWithValue(
                        "@XmlData",
                        xmlData
                    );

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
                TempData["msg"] =
                    ex.Message;

                return View(
                    "POCreation",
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

                doc.LoadXml(xml);
            }

            XmlNode master =
                doc.SelectSingleNode(
                    "/Root/Master");

            model.POID =
                Convert.ToInt64(
                    master.Attributes["POID"].Value);

            model.PONO =
                master.Attributes["PONO"].Value;

            model.CompanyName =
                master.Attributes["Companyname"].Value;

            model.SupplierName =
                master.Attributes["SupplierName"].Value;

            model.Currency =
                master.Attributes["Currency"].Value;

            model.PaymentTerm =
                master.Attributes["PaymentTerm"].Value;

            model.PaymentMode =
                master.Attributes["PaymentMode"].Value;

            model.POType =
                master.Attributes["POType"].Value;

            model.CreatedBy =
                master.Attributes["CreatedBy"].Value;

            model.ApprovalName =
                master.Attributes["ApprovalName"].Value;

            model.Remarks =
                master.Attributes["Remarks"].Value;

            model.PODate =
                Convert.ToDateTime(
                    master.Attributes["PODate"].Value);
            model.CompanyAddress =
            master.Attributes["CompanyAddress"]
            .Value;

            model.SupplierAddress =
                master.Attributes["SupplierAddress"]
                .Value;

            foreach (
                XmlNode detail
                in master.SelectNodes("Detail"))
            {
                model.Details.Add(
                    new POSheetDetail
                    {
                        PODetailID =
                            Convert.ToInt64(
                                detail.Attributes["PODetailID"]
                                .Value),

                        ItemName =
                            detail.Attributes["ItemName"]
                            .Value,

                        Unit =
                            detail.Attributes["Unit"]
                            .Value,

                        POQty =
                            Convert.ToDecimal(
                                detail.Attributes["POQty"]
                                .Value),

                        Rate =
                            Convert.ToDecimal(
                                detail.Attributes["Rate"]
                                .Value),

                        Amount =
                            Convert.ToDecimal(
                                detail.Attributes["Amount"]
                                .Value)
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
                    + item.POQty
                    + "</POQty>");

                sb.Append("<Rate>"
                    + item.Rate
                    + "</Rate>");

                sb.Append("<Amount>"
                    + item.Amount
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

                cmd.Parameters.AddWithValue(
                    "@CompanyID",
                    Session["CompanyID"]);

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
                                node.Attributes["POID"]
                                .Value),

                        PONo =
                            node.Attributes["PONo"]
                            .Value,

                        SupplierName =
                            node.Attributes["SupplierName"]
                            .Value,

                        TotalAmount =
                            Convert.ToDecimal(
                                node.Attributes["TotalAmount"]
                                .Value),

                        PODate =
                            Convert.ToDateTime(
                                node.Attributes["PODate"]
                                .Value),

                        CreationDate =
                            Convert.ToDateTime(
                                node.Attributes["CreationDate"]
                                .Value),

                        CreatedBy =
                            node.Attributes["CreatedBy"]
                            .Value
                    });
            }

            return View(list);
        }

        [HttpPost]
        public JsonResult UpdatePOStatus(
     POApprovalRequest request)
        {
            foreach (var item
                in request.Items)
            {
                using (SqlConnection con =
                    new SqlConnection(connectionString))
                {
                    SqlCommand cmd =
                        new SqlCommand(
                            "USP_PO_UpdateStatus",
                            con);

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
                        Session["UserID"]);

                    cmd.Parameters.AddWithValue(
                        "@Remarks",
                        item.Remarks ?? "");

                    con.Open();

                    cmd.ExecuteNonQuery();

                    con.Close();
                }
            }

            return Json(true);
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