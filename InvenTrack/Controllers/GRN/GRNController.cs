using System;
using System.Globalization;
using InvenTrack.Extensions;
using InvenTrack.Services;
using System.Collections.Generic;
using System.Data.SqlClient;
using System.Data;
using System.Linq;
using System.Web;
using System.Web.Mvc;
using System.Xml;
using InvenTrack.Models.GRN;
using System.Configuration;

namespace InvenTrack.Controllers.GRN
{
    public class GRNController : BaseController
    {
        // GET: GRN (there is no separate index page)
        public ActionResult Index()
        {
            return RedirectToAction("PendingPOForGRN");
        }


        public ActionResult PendingPOForGRN(
    string poNo = "",
    long supplierId = 0,
    long companyId = 0,
    DateTime? fromDate = null,
    DateTime? toDate = null)
        {
            ViewBag.Suppliers =
                GetSuppliers();

            ViewBag.Companies =
                GetCompanies();

            List<PendingPOForGRNModel> list =
                GetPendingPOForGRN(
                    poNo,
                    supplierId,
                    companyId,
                    fromDate,
                    toDate);

            return View(list);
        }

        private List<SelectListItem>
GetCompanies()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(@"
            SELECT
                CompanyID,
                CompanyName
            FROM Company_Setup
            ORDER BY CompanyName", con);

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
            }

            return list;
        }

        private List<SelectListItem>
GetSuppliers()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(@"
            SELECT
                SupplierID,
                SupplierName
            FROM Supplier_Setup
            ORDER BY SupplierName", con);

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
                        });
                }
            }

            return list;
        }

        [HttpGet]
        public JsonResult GetPONumbers(
    string term)
        {
            List<string> list =
                new List<string>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(@"
            SELECT TOP 20
                PONo
            FROM POMaster
            WHERE PONo LIKE @Search
            ORDER BY POID DESC", con);

                cmd.Parameters.AddWithValue(
                    "@Search",
                    "%" + term + "%");

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    list.Add(
                        dr["PONo"]
                        .ToString());
                }
            }

            return Json(
                list,
                JsonRequestBehavior.AllowGet);
        }

        private List<PendingPOForGRNModel>
GetPendingPOForGRN(
    string poNo,
    long supplierId,
    long companyId,
    DateTime? fromDate,
    DateTime? toDate)
        {
            List<PendingPOForGRNModel> list =
                new List<PendingPOForGRNModel>();

            string xml = "";

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(
                        "USP_PO_PendingForGRN",
                        con);

                cmd.CommandType =
                    CommandType.StoredProcedure;

                cmd.Parameters.AddWithValue(
                    "@PONo",
                    poNo ?? "");

                cmd.Parameters.AddWithValue(
                "@SupplierID",
                supplierId);

                cmd.Parameters.AddWithValue(
                    "@CompanyID",
                    companyId);

                cmd.Parameters.AddWithValue(
                    "@FromDate",
                    (object)fromDate ??
                    DBNull.Value);

                cmd.Parameters.AddWithValue(
                    "@ToDate",
                    (object)toDate ??
                    DBNull.Value);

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

            if (!string.IsNullOrEmpty(xml))
            {
                XmlDocument doc =
                    new XmlDocument();

                doc.LoadXml(xml);

                foreach (
                    XmlNode node
                    in doc.SelectNodes(
                        "/Root/PO"))
                {
                    PendingPOForGRNModel obj =
                        new PendingPOForGRNModel();

                    obj.POID =
                        Convert.ToInt64(
                            node.Attr("POID"));

                    obj.PONo =
                        node.Attr("PONo");

                    obj.PODate =
                        Convert.ToDateTime(
                            node.Attr("PODate"));

                    obj.SupplierName =
                        node.Attr("SupplierName");

                    obj.TotalPOQty =
                        Convert.ToDecimal(
                            node.Attr("TotalPOQty"));

                    obj.ReceivedQty =
                        Convert.ToDecimal(
                            node.Attr("ReceivedQty"));

                    obj.BalanceQty =
                        Convert.ToDecimal(
                            node.Attr("BalanceQty"));

                    obj.Status =
                        node.Attr("Status");

                    list.Add(obj);
                }
            }

            return list;
        }

        public ActionResult CreateGRN(long id)
        {
            GRNCreateModel model =
                GetPOForGRN(id);

            if (model == null)
            {
                return HttpNotFound("Purchase order not found.");
            }

            string status = GetPOStatus(id);
            if (status != "Approved")
            {
                TempData["msg"] =
                    "PO " + model.PONo + " is " + (string.IsNullOrEmpty(status) ? "not approved" : status) +
                    ". Goods can only be received against an approved purchase order.";

                return RedirectToAction("PendingPOForGRN");
            }

            if (!model.Details.Any(d => d.BalanceQty > 0))
            {
                TempData["msg"] =
                    "All items of PO " + model.PONo + " are already received.";

                return RedirectToAction("PendingPOForGRN");
            }

            return View(
                "~/Views/GRN/CreateGRN.cshtml",
                model);
        }

        /// <summary>PO data for the GRN form, or null when the PO does not exist.</summary>
        private GRNCreateModel
GetPOForGRN(long poId)
        {
            GRNCreateModel model =
                new GRNCreateModel();

            model.Details =
                new List<GRNCreateDetailModel>();

            string xml = "";

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(
                        "USP_GRN_GetPOData",
                        con);

                cmd.CommandType =
                    CommandType.StoredProcedure;

                cmd.Parameters.AddWithValue(
                    "@POID",
                    poId);

                con.Open();

                XmlReader reader =
                    cmd.ExecuteXmlReader();

                while (reader.Read())
                {
                    xml +=
                        reader.ReadOuterXml();
                }
            }

            XmlDocument doc =
                XmlExtensions.LoadOrNull(xml);

            XmlNode master =
                doc == null
                ? null
                : doc.SelectSingleNode("/Root/Master");

            if (master == null)
            {
                return null;
            }

            model.POID =
                Convert.ToInt64(
                    master.Attr("POID"));

            model.PONo =
                master.Attr("PONo");

            model.PODate =
                Convert.ToDateTime(
                    master.Attr("PODate"));

            model.SupplierID =
                Convert.ToInt64(
                    master.Attr("SupplierID"));

            model.SupplierName =
                master.Attr("SupplierName");

            model.WarehouseID =
                Convert.ToInt32(
                    master.Attr("WarehouseID"));

            model.WarehouseName =
                master.Attr("WarehouseName");

            model.SupplierPrefix =
                master.Attr("SupplierPrefix");

            foreach (
                XmlNode detail
                in master.SelectNodes("Detail"))
            {
                GRNCreateDetailModel row =
                    new GRNCreateDetailModel();

                row.PODetailID =
                    Convert.ToInt64(
                        detail.Attr("PODetailID"));

                row.ItemID =
                    Convert.ToInt32(
                        detail.Attr("ItemID"));

                row.ItemName =
                    detail.Attr("ItemName");

                row.UnitID =
                    Convert.ToInt32(
                        detail.Attr("UnitID"));

                row.UnitName =
                    detail.Attr("UnitName");

                row.POQty =
                    ToDecimal(detail.Attr("POQty"));

                row.PreviousReceivedQty =
                    ToDecimal(detail.Attr("PreviousReceivedQty"));

                row.BalanceQty =
                    ToDecimal(detail.Attr("BalanceQty"));

                row.Rate =
                    ToDecimal(detail.Attr("Rate"));

                model.Details.Add(row);
            }

            model.GRNNo =
                NewGRNNo();

            model.GRNDate =
                DateTime.Today;

            return model;
        }

        private string GetPOStatus(long poId)
        {
            using (SqlConnection con =
                new SqlConnection(connectionString))
            using (SqlCommand cmd =
                new SqlCommand("SELECT Status FROM POMaster WHERE POID = @POID", con))
            {
                cmd.Parameters.AddWithValue("@POID", poId);
                con.Open();
                return Convert.ToString(cmd.ExecuteScalar());
            }
        }

        private static string NewGRNNo()
        {
            return "GRN-" +
                DateTime.Now
                .ToString("yyyyMMddHHmmss");
        }

        /// <summary>Numbers in FOR XML output always use "." (invariant culture).</summary>
        private static decimal ToDecimal(string value)
        {
            return string.IsNullOrEmpty(value)
                ? 0
                : decimal.Parse(value, NumberStyles.Number, CultureInfo.InvariantCulture);
        }

        private static string Num(decimal value)
        {
            return value.ToString(CultureInfo.InvariantCulture);
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public ActionResult SaveGRN(
    GRNCreateModel model)
        {
            if (model == null || model.Details == null ||
                !model.Details.Any(d => d.ReceiveQty > 0))
            {
                return ShowGRNError(
                    model,
                    "Enter a receive quantity for at least one item.");
            }

            if (DateFormat.IsUnset(model.GRNDate))
            {
                model.GRNDate = DateTime.Today;
            }

            // number is assigned when saving, so a re-submitted form gets a new one
            model.GRNNo = NewGRNNo();

            XmlDocument doc =
                new XmlDocument();

            XmlElement root =
                doc.CreateElement("Root");

            doc.AppendChild(root);

            XmlElement master =
                doc.CreateElement("Master");

            master.SetAttribute("GRNNo", model.GRNNo);
            master.SetAttribute("GRNDate", model.GRNDate.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture));
            master.SetAttribute("POID", model.POID.ToString(CultureInfo.InvariantCulture));
            master.SetAttribute("SupplierID", model.SupplierID.ToString(CultureInfo.InvariantCulture));
            master.SetAttribute("WarehouseID", model.WarehouseID.ToString(CultureInfo.InvariantCulture));
            master.SetAttribute("CreatedBy", UserID.ToString(CultureInfo.InvariantCulture));
            master.SetAttribute("CompanyID", CompanyID.ToString(CultureInfo.InvariantCulture));
            master.SetAttribute("BusinessID", BusinessID.ToString(CultureInfo.InvariantCulture));
            master.SetAttribute("VehicleNo", model.VehicleNo ?? "");
            master.SetAttribute("ChallanNo", model.ChallanNo ?? "");
            master.SetAttribute("InvoiceNo", model.InvoiceNo ?? "");
            master.SetAttribute("Remarks", model.Remarks ?? "");

            root.AppendChild(master);

            // Item, unit, PO qty and rate are taken from the PO line by USP_GRN_Save;
            // only the receiving details entered on the form are sent.
            foreach (var item in model.Details)
            {
                if (item.ReceiveQty <= 0)
                    continue;

                XmlElement detail =
                    doc.CreateElement("Detail");

                detail.SetAttribute("PODetailID", item.PODetailID.ToString(CultureInfo.InvariantCulture));
                detail.SetAttribute("ItemID", item.ItemID.ToString(CultureInfo.InvariantCulture));
                detail.SetAttribute("UnitID", item.UnitID.ToString(CultureInfo.InvariantCulture));
                detail.SetAttribute("ReceiveQty", Num(item.ReceiveQty));
                detail.SetAttribute("LotNo", item.LotNo ?? "");
                detail.SetAttribute("BatchNo", item.BatchNo ?? "");

                master.AppendChild(detail);
            }

            long grnId;

            try
            {
                using (SqlConnection con =
                    new SqlConnection(connectionString))
                {
                    SqlCommand cmd =
                        new SqlCommand(
                            "USP_GRN_Save",
                            con);

                    cmd.CommandType =
                        CommandType.StoredProcedure;

                    cmd.Parameters.Add("@XML", SqlDbType.Xml).Value =
                        doc.OuterXml;

                    con.Open();

                    grnId =
                        Convert.ToInt64(
                            cmd.ExecuteScalar());
                }
            }
            catch (Exception ex)
            {
                return ShowGRNError(
                    model,
                    ErrorHelper.Friendly(ex, "save the GRN"));
            }

            return RedirectToAction(
             "PermanentReceivingReport",
             new
             {
                 id = grnId
             });
        }

        /// <summary>
        /// Shows the GRN form again with an error, keeping what the user typed
        /// (receive qty, lot, batch, vehicle ...) and reloading the PO figures.
        /// </summary>
        private ActionResult ShowGRNError(
            GRNCreateModel posted,
            string message)
        {
            GRNCreateModel model =
                posted == null
                ? null
                : GetPOForGRN(posted.POID);

            if (model == null)
            {
                TempData["msg"] = message;
                return RedirectToAction("PendingPOForGRN");
            }

            model.GRNDate = DateFormat.IsUnset(posted.GRNDate) ? DateTime.Today : posted.GRNDate;
            model.VehicleNo = posted.VehicleNo;
            model.ChallanNo = posted.ChallanNo;
            model.InvoiceNo = posted.InvoiceNo;
            model.Remarks = posted.Remarks;

            if (posted.Details != null)
            {
                foreach (var row in model.Details)
                {
                    var entered = posted.Details.FirstOrDefault(d => d.PODetailID == row.PODetailID);
                    if (entered == null) continue;
                    row.ReceiveQty = entered.ReceiveQty;
                    row.LotNo = entered.LotNo;
                    row.BatchNo = entered.BatchNo;
                }
            }

            ModelState.Clear();
            ModelState.AddModelError("", message);

            return View(
                "~/Views/GRN/CreateGRN.cshtml",
                model);
        }


        public ActionResult PermanentReceivingReport(
    long id)
        {
            GRNReportModel model =
                GetGRNReport(id);

            if (model == null)
            {
                return HttpNotFound("GRN not found.");
            }

            return View(
                "~/Views/GRN/PermanentReceivingReport.cshtml",
                model);
        }
        private GRNReportModel GetGRNReport(
    long grnId)
        {
            GRNReportModel model =
                new GRNReportModel();

            model.Details =
                new List<GRNReportDetailModel>();

            string xml = "";

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(
                        "USP_GRN_Report",
                        con);

                cmd.CommandType =
                    CommandType.StoredProcedure;

                cmd.Parameters.AddWithValue(
                    "@GRNID",
                    grnId);

                con.Open();

                XmlReader reader =
                    cmd.ExecuteXmlReader();

                while (reader.Read())
                {
                    xml +=
                        reader.ReadOuterXml();
                }
            }

            XmlDocument doc =
                XmlExtensions.LoadOrNull(xml);

            if (doc == null)
            {
                return null;   // GRN not found
            }

            XmlNode master =
                doc.SelectSingleNode(
                    "/Root/Master");

            model.GRNID =
                Convert.ToInt64(
                    master.Attr("GRNID"));

            model.GRNNo =
                master.Attr("GRNNo");

            model.PONo =
                master.Attr("PONo");

            model.SupplierName =
                master.Attr("SupplierName");

            model.VehicleNo =
                master.Attr("VehicleNo");

            model.ChallanNo =
                master.Attr("ChallanNo");

            model.InvoiceNo =
                master.Attr("InvoiceNo");

            model.Remarks =
                master.Attr("Remarks");

            model.GRNDate =
                Convert.ToDateTime(
                    master.Attr("GRNDate"));

            foreach (XmlNode detail
                in doc.SelectNodes(
                    "/Root/Master/Detail"))
            {
                GRNReportDetailModel row =
                    new GRNReportDetailModel();

                row.ItemName =
                    detail.Attr("ItemName");

                row.UnitName =
                    detail.Attr("UnitName");

                row.ReceiveQty =
                    Convert.ToDecimal(
                        detail.Attr("ReceiveQty"));

                row.Rate =
                    Convert.ToDecimal(
                        detail.Attr("Rate"));

                row.Amount =
                    Convert.ToDecimal(
                        detail.Attr("Amount"));

                row.LotNo =
                    detail.Attr("LotNo");

                row.BatchNo =
                    detail.Attr("BatchNo");

                model.TotalQty +=
                    row.ReceiveQty;

                model.TotalAmount +=
                    row.Amount;

                model.Details.Add(row);
            }

            return model;
        }

    }

}
