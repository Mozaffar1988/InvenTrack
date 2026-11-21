using System;
using System.Collections.Generic;
using System.Data.SqlClient;
using System.Data;
using System.Linq;
using System.Web;
using System.Web.Mvc;
using System.Xml;
using InvenTrack.Models.GRN;
using System.Configuration;
using System.Data.SqlClient;
using System.Collections.Generic;

namespace InvenTrack.Controllers.GRN
{
    public class GRNController : BaseController
    {
        string connectionString =
        ConfigurationManager
        .ConnectionStrings["InvenTrackConnection"]
        .ConnectionString;
        // GET: GRN
        public ActionResult Index()
        {
            return View();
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
                            node.Attributes["POID"]
                            .Value);

                    obj.PONo =
                        node.Attributes["PONo"]
                        .Value;

                    obj.PODate =
                        Convert.ToDateTime(
                            node.Attributes["PODate"]
                            .Value);

                    obj.SupplierName =
                        node.Attributes["SupplierName"]
                        .Value;

                    obj.TotalPOQty =
                        Convert.ToDecimal(
                            node.Attributes["TotalPOQty"]
                            .Value);

                    obj.ReceivedQty =
                        Convert.ToDecimal(
                            node.Attributes["ReceivedQty"]
                            .Value);

                    obj.BalanceQty =
                        Convert.ToDecimal(
                            node.Attributes["BalanceQty"]
                            .Value);

                    obj.Status =
                        node.Attributes["Status"]
                        .Value;

                    list.Add(obj);
                }
            }

            return list;
        }

        public ActionResult CreateGRN(long id)
        {
            GRNCreateModel model =
                GetPOForGRN(id);

            return View(
                "~/Views/GRN/CreateGRN.cshtml",
                model);
        }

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
                new XmlDocument();

            doc.LoadXml(xml);

            XmlNode master =
                doc.SelectSingleNode(
                    "/Root/Master");

            if (master != null)
            {
                model.POID =
                    Convert.ToInt64(
                        master.Attributes["POID"]
                        .Value);

                model.PONo =
                    master.Attributes["PONo"]
                    .Value;

                model.PODate =
                    Convert.ToDateTime(
                        master.Attributes["PODate"]
                        .Value);

                model.SupplierID =
                    Convert.ToInt64(
                        master.Attributes["SupplierID"]
                        .Value);

                model.SupplierName =
                    master.Attributes["SupplierName"]
                    .Value;

                model.WarehouseID =
                    Convert.ToInt32(
                        master.Attributes["WarehouseID"]
                        .Value);

                model.WarehouseName =
                    master.Attributes["WarehouseName"]
                    .Value;
                model.SupplierPrefix =
                master.Attributes[
                "SupplierPrefix"]
                .Value;
            }

            if (master != null)
            {
                foreach (
                    XmlNode detail
                    in master.SelectNodes("Detail"))
                {
                    GRNCreateDetailModel row =
                        new GRNCreateDetailModel();

                    row.PODetailID =
                        Convert.ToInt64(
                            detail.Attributes["PODetailID"].Value);

                    row.ItemID =
                        Convert.ToInt32(
                            detail.Attributes["ItemID"].Value);

                    row.ItemName =
                        detail.Attributes["ItemName"].Value;

                    row.UnitID =
                        Convert.ToInt32(
                            detail.Attributes["UnitID"].Value);

                    row.UnitName =
                        detail.Attributes["UnitName"].Value;

                    row.POQty =
                        Convert.ToDecimal(
                            detail.Attributes["POQty"].Value);

                    row.PreviousReceivedQty =
                        Convert.ToDecimal(
                            detail.Attributes["PreviousReceivedQty"].Value);

                    row.BalanceQty =
                        Convert.ToDecimal(
                            detail.Attributes["BalanceQty"].Value);

                    row.Rate =
                        Convert.ToDecimal(
                            detail.Attributes["Rate"].Value);

                    model.Details.Add(row);
                }
            }

            model.GRNNo =
                "GRN-" +
                DateTime.Now
                .ToString("yyyyMMddHHmmss");

            model.GRNDate =
                DateTime.Today;

            return model;
        }
        [HttpPost]
        public ActionResult SaveGRN(
    GRNCreateModel model)
        {
            //throw new Exception("POID=" + model.POID +", SupplierID=" + model.SupplierID + ", GRNNo=" + model.GRNNo);

            XmlDocument doc =
                new XmlDocument();

            XmlElement root =
                doc.CreateElement("Root");

            doc.AppendChild(root);

            XmlElement master =
                doc.CreateElement("Master");

            master.SetAttribute(
                "GRNNo",
                model.GRNNo);

            master.SetAttribute(
                "GRNDate",
                model.GRNDate
                .ToString("yyyy-MM-dd"));

            master.SetAttribute(
                "POID",
                model.POID.ToString());

            master.SetAttribute(
                "SupplierID",
                model.SupplierID.ToString());

            master.SetAttribute(
                "WarehouseID",
                model.WarehouseID.ToString());

            master.SetAttribute(
                "CreatedBy",
                Session["UserID"]
                .ToString());

            master.SetAttribute(
                "CompanyID",
                Session["CompanyID"]
                .ToString());

            master.SetAttribute(
                "BusinessID",
                Session["BusinessID"]
                .ToString());

            master.SetAttribute(
            "VehicleNo",
            model.VehicleNo ?? "");

            master.SetAttribute(
                "ChallanNo",
                model.ChallanNo ?? "");

            master.SetAttribute(
                "InvoiceNo",
                model.InvoiceNo ?? "");

            master.SetAttribute(
                "Remarks",
                model.Remarks ?? "");


            root.AppendChild(master);

            foreach (var item in model.Details)
            {
                /*
               if (item.ReceiveQty <= item.BalanceQty)
               {
                   throw new Exception(
                       "Receive Qty cannot exceed Balance Qty.\n" +
                       "Item ID : " +
                       item.ItemID);
               }
               
               if (item.ReceiveQty < 0)
               {
                   throw new Exception(
                       "Invalid Receive Qty.");
               }
               */
                if (item.ReceiveQty <= 0)
                 continue;

                XmlElement detail =
                    doc.CreateElement("Detail");

                detail.SetAttribute(
                    "PODetailID",
                    item.PODetailID
                    .ToString());

                detail.SetAttribute(
                    "ItemID",
                    item.ItemID
                    .ToString());

                detail.SetAttribute(
                    "UnitID",
                    item.UnitID
                    .ToString());

                detail.SetAttribute(
                    "POQty",
                    item.POQty
                    .ToString());

                detail.SetAttribute(
                    "PreviousReceivedQty",
                    item.PreviousReceivedQty
                    .ToString());

                detail.SetAttribute(
                    "ReceiveQty",
                    item.ReceiveQty
                    .ToString());

                detail.SetAttribute(
                    "Rate",
                    item.Rate
                    .ToString());

                detail.SetAttribute(
                    "Amount",
                    (
                        item.ReceiveQty *
                        item.Rate)
                    .ToString());

                detail.SetAttribute(
                    "LotNo",
                    item.LotNo ?? "");

                detail.SetAttribute(
                    "BatchNo",
                    item.BatchNo ?? "");

                master.AppendChild(detail);
            }


            string xml =
                doc.OuterXml;
            //System.IO.File.WriteAllText(@"D:\GRN.xml",xml);
            long grnId = 0;
            using (SqlConnection con =
                new SqlConnection(connectionString))
            {

                SqlCommand cmd =
                    new SqlCommand(
                        "USP_GRN_Save",
                        con);

                cmd.CommandType =
                    CommandType.StoredProcedure;

                cmd.Parameters.AddWithValue(
                    "@XML",
                    xml);

                //con.Open();

                //cmd.ExecuteNonQuery();
                con.Open();

                 grnId =
                    Convert.ToInt64(
                        cmd.ExecuteScalar());

                con.Close();
            }

            // return RedirectToAction("PendingPOForGRN");
            return RedirectToAction(
             "PermanentReceivingReport",
             new
             {
                 id = grnId
             });
        }

        public ActionResult PermanentReceivingReport(
    long id)
        {
            GRNReportModel model =
                GetGRNReport(id);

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
                new XmlDocument();

            doc.LoadXml(xml);

            XmlNode master =
                doc.SelectSingleNode(
                    "/Root/Master");

            model.GRNID =
                Convert.ToInt64(
                    master.Attributes["GRNID"]
                    .Value);

            model.GRNNo =
                master.Attributes["GRNNo"]
                .Value;

            model.PONo =
                master.Attributes["PONo"]
                .Value;

            model.SupplierName =
                master.Attributes["SupplierName"]
                .Value;

            model.VehicleNo =
                master.Attributes["VehicleNo"]
                .Value;

            model.ChallanNo =
                master.Attributes["ChallanNo"]
                .Value;

            model.InvoiceNo =
                master.Attributes["InvoiceNo"]
                .Value;

            model.Remarks =
                master.Attributes["Remarks"]
                .Value;

            model.GRNDate =
                Convert.ToDateTime(
                    master.Attributes["GRNDate"]
                    .Value);

            foreach (XmlNode detail
                in doc.SelectNodes(
                    "/Root/Master/Detail"))
            {
                GRNReportDetailModel row =
                    new GRNReportDetailModel();

                row.ItemName =
                    detail.Attributes["ItemName"]
                    .Value;

                row.UnitName =
                    detail.Attributes["UnitName"]
                    .Value;

                row.ReceiveQty =
                    Convert.ToDecimal(
                        detail.Attributes["ReceiveQty"]
                        .Value);

                row.Rate =
                    Convert.ToDecimal(
                        detail.Attributes["Rate"]
                        .Value);

                row.Amount =
                    Convert.ToDecimal(
                        detail.Attributes["Amount"]
                        .Value);

                row.LotNo =
                    detail.Attributes["LotNo"]
                    .Value;

                row.BatchNo =
                    detail.Attributes["BatchNo"]
                    .Value;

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