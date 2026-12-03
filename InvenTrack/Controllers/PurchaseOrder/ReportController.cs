using System;
using InvenTrack.Extensions;
using System.Collections.Generic;
using System.Configuration;
using System.Data;
using System.Data.SqlClient;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Web;
using System.Web.Mvc;
using System.Xml;
using InvenTrack.Models;
using InvenTrack.Models.PurchaseOrder;
using InvenTrack.Models.ReportModels;
using InvenTrack.Services;

namespace InvenTrack.Controllers
{
    public class ReportController : BaseController
    {


        #region PO REPORT

        public ActionResult POReport()
        {
            POReportModel model =
                new POReportModel();

            model.Companies =
                GetCompanies();

            model.Suppliers =
                GetSuppliers();

            model.Status =
                "All";

            return View(
                "~/Views/Report/POReport.cshtml",
                model);
        }

        [HttpPost]
        public ActionResult POReport(
            POReportModel model)
        {
            DateTime from = model.FromDate, to = model.ToDate;
            NormalizeRange(ref from, ref to);
            model.FromDate = from;
            model.ToDate = to;

            model.Companies =
                GetCompanies();

            model.Suppliers =
                GetSuppliers();

            string xml = "";

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(
                        "USP_PO_Report",
                        con);

                cmd.CommandType =
                    CommandType.StoredProcedure;

                cmd.Parameters.AddWithValue(
                    "@FromDate",
                    model.FromDate);

                cmd.Parameters.AddWithValue(
                    "@ToDate",
                    model.ToDate);

                cmd.Parameters.AddWithValue(
                    "@CompanyID",
                    model.CompanyID);

                cmd.Parameters.AddWithValue(
                    "@SupplierID",
                    model.SupplierID);

                cmd.Parameters.AddWithValue(
                    "@PONo",
                    model.PONo ?? "");

                cmd.Parameters.AddWithValue(
                    "@Status",
                    model.Status ?? "All");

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

                foreach (XmlNode node
                    in doc.SelectNodes("/Root/PO"))
                {
                    model.Data.Add(
                        new POReportRow
                        {
                            POID =
                                Convert.ToInt64(
                                    node.Attr("POID")),

                            PONo =
                                node.Attr("PONo"),

                            CompanyName =
                                node.Attr("CompanyName"),

                            SupplierName =
                                node.Attr("SupplierName"),

                            Status =
                                node.Attr("Status"),

                            CreatedBy =
                                node.Attr("CreatedBy"),

                            ApprovedBy =
                                node.Attr("ApprovedBy"),

                            TotalAmount =
                                Convert.ToDecimal(
                                    node.Attr("TotalAmount")),

                            PODate =
                                Convert.ToDateTime(
                                    node.Attr("PODate"))
                        });
                }
            }

            Session["POReportData"] =
       model.Data;
            return View(
                "~/Views/Report/POReport.cshtml",
                model);
        }

        #endregion

        #region COMPANY

        private List<SelectListItem>
            GetCompanies()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(
                        @"SELECT
                            CompanyID,
                            CompanyName
                          FROM Company_Setup
                          ORDER BY CompanyName",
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

        #endregion

        #region SUPPLIER

        private List<SelectListItem>
            GetSuppliers()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(
                        @"SELECT
                            SupplierID,
                            SupplierName
                          FROM Supplier_Setup
                          ORDER BY SupplierName",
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
                                dr["SupplierID"]
                                .ToString(),

                            Text =
                                dr["SupplierName"]
                                .ToString()
                        });
                }

                con.Close();
            }

            return list;
        }

        #endregion

        /// <summary>
        /// Empty date boxes post as DateTime.MinValue, which SQL Server's datetime
        /// cannot store (the query would fail). Use the default last-month range
        /// instead, and swap the dates if they were entered the wrong way round.
        /// </summary>
        private static void NormalizeRange(ref DateTime from, ref DateTime to)
        {
            if (DateFormat.IsUnset(to))
                to = DateTime.Today;

            if (DateFormat.IsUnset(from))
                from = to.AddMonths(-1);

            if (from > to)
            {
                DateTime swap = from;
                from = to;
                to = swap;
            }
        }

        #region EXCEL EXPORT

        [HttpPost]
        public ActionResult ExportPOReport()
        {
            List<POReportRow> data =
                Session["POReportData"]
                as List<POReportRow>;

            if (data == null)
            {
                return RedirectToAction("POReport");
            }

            string currency = CompanySettingsService.Current.Currency;

            var rows = data.Select(item => new[]
            {
                item.PONo,
                item.PODate.ToString("dd-MMM-yyyy"),
                item.CompanyName,
                item.SupplierName,
                item.TotalAmount.ToString("0.00", CultureInfo.InvariantCulture),
                item.Status
            });

            return ExcelFile(
                "Purchase Order Report",
                new[] { "PO No", "PO Date", "Company", "Supplier", "Amount (" + currency + ")", "Status" },
                rows,
                "POReport");
        }

        [HttpPost]
        public ActionResult ExportRequisitionReport()
        {
            List<RequisitionReportRow> data =
                Session["ReqReportData"]
                as List<RequisitionReportRow>;

            if (data == null)
            {
                return RedirectToAction("RequisitionReport");
            }

            var rows = data.Select(item => new[]
            {
                item.ReqNo,
                item.ReqDate.ToString("dd-MMM-yyyy"),
                item.CompanyName,
                item.WarehouseName,
                item.Status,
                item.CreatedBy,
                item.CreationDate.ToString("dd-MMM-yyyy HH:mm")
            });

            return ExcelFile(
                "Requisition Report",
                new[] { "Requisition No", "Date", "Company", "Warehouse", "Status", "Created By", "Created On" },
                rows,
                "RequisitionReport");
        }

        /// <summary>
        /// Builds an Excel-readable HTML table with the company header on top.
        /// </summary>
        private FileResult ExcelFile(
            string title,
            string[] headers,
            IEnumerable<string[]> rows,
            string fileName)
        {
            var company = CompanySettingsService.Current;
            Func<string, string> enc = HttpUtility.HtmlEncode;
            int span = headers.Length;

            var sb = new StringBuilder();
            sb.Append("<html><head><meta charset=\"utf-8\" /></head><body><table border=\"1\">");
            sb.Append("<tr><td colspan=\"" + span + "\" style=\"font-size:16pt;font-weight:bold\">" + enc(company.CompanyName) + "</td></tr>");
            if (!string.IsNullOrEmpty(company.ContactLine))
            {
                sb.Append("<tr><td colspan=\"" + span + "\">" + enc(company.ContactLine) + "</td></tr>");
            }
            sb.Append("<tr><td colspan=\"" + span + "\" style=\"font-size:12pt;font-weight:bold\">" + enc(title) + "</td></tr>");
            sb.Append("<tr><td colspan=\"" + span + "\">Generated " + DateTime.Now.ToString("dd-MMM-yyyy HH:mm") + "</td></tr>");
            sb.Append("<tr><td colspan=\"" + span + "\"></td></tr>");

            sb.Append("<tr>");
            foreach (string h in headers)
            {
                sb.Append("<th style=\"background:#e8f5f3\">" + enc(h) + "</th>");
            }
            sb.Append("</tr>");

            foreach (string[] row in rows)
            {
                sb.Append("<tr>");
                foreach (string cell in row)
                {
                    sb.Append("<td>" + enc(cell ?? "") + "</td>");
                }
                sb.Append("</tr>");
            }

            sb.Append("</table></body></html>");

            return File(
                Encoding.UTF8.GetPreamble().Concat(Encoding.UTF8.GetBytes(sb.ToString())).ToArray(),
                "application/vnd.ms-excel",
                fileName + "_" + DateTime.Now.ToString("yyyyMMdd") + ".xls");
        }

        #endregion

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
            ORDER BY POID DESC",

                    con);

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

        private List<SelectListItem>
    GetWarehouses()
        {
            List<SelectListItem> list =
                new List<SelectListItem>();

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                string query = @"

        SELECT
            ID,
            WarehouseName
        FROM Warehouse_Setup
        ORDER BY WarehouseName";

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
                                dr["ID"]
                                .ToString(),

                            Text =
                                dr["WarehouseName"]
                                .ToString()
                        });
                }

                con.Close();
            }

            return list;
        }


        public ActionResult RequisitionReport()
        {
            RequisitionReportModel model =
                new RequisitionReportModel();

            model.FromDate =
                DateTime.Today.AddMonths(-1);

            model.ToDate =
                DateTime.Today;

            model.Companies =
                GetCompanies();

            model.Warehouses =
                GetWarehouses();

            model.Status =
                "All";

            return View(model);
        }

        [HttpGet]
        public JsonResult GetRequisitionNumbers(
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
                ReqNo
            FROM Requisition
            WHERE ReqNo LIKE @Search
              AND ReqNo NOT LIKE 'MR-%'   -- purchase requisition report only
            ORDER BY ID DESC",

                    con);

                cmd.Parameters.AddWithValue(
                    "@Search",
                    "%" + term + "%");

                con.Open();

                SqlDataReader dr =
                    cmd.ExecuteReader();

                while (dr.Read())
                {
                    list.Add(
                        dr["ReqNo"]
                        .ToString());
                }
            }

            return Json(
                list,
                JsonRequestBehavior.AllowGet);
        }

        [HttpPost]
        public ActionResult RequisitionReport(
    RequisitionReportModel model)
        {
            DateTime from = model.FromDate, to = model.ToDate;
            NormalizeRange(ref from, ref to);
            model.FromDate = from;
            model.ToDate = to;

            model.Companies =
                GetCompanies();

            model.Warehouses =
                GetWarehouses();

            string xml = "";

            using (SqlConnection con =
                new SqlConnection(connectionString))
            {
                SqlCommand cmd =
                    new SqlCommand(
                        "USP_Requisition_Report",
                        con);

                cmd.CommandType =
                    CommandType.StoredProcedure;

                cmd.Parameters.AddWithValue(
                    "@FromDate",
                    model.FromDate);

                cmd.Parameters.AddWithValue(
                    "@ToDate",
                    model.ToDate);

                cmd.Parameters.AddWithValue(
                    "@CompanyID",
                    model.CompanyID);

                cmd.Parameters.AddWithValue(
                    "@WarehouseID",
                    model.WarehouseID);

                cmd.Parameters.AddWithValue(
                    "@ReqNo",
                    model.ReqNo ?? "");

                cmd.Parameters.AddWithValue(
                    "@Status",
                    model.Status ?? "All");

                con.Open();

                XmlReader reader =
                    cmd.ExecuteXmlReader();

                while (reader.Read())
                {
                    xml +=
                        reader.ReadOuterXml();
                }
            }

            if (!string.IsNullOrEmpty(xml))
            {
                XmlDocument doc =
                    new XmlDocument();

                doc.LoadXml(xml);

                foreach (
                    XmlNode node
                    in doc.SelectNodes(
                        "/Root/Requisition"))
                {
                    model.Data.Add(
                        new RequisitionReportRow
                        {
                            ReqID =
                                Convert.ToInt64(
                                    node.Attr("ReqID")),

                            ReqNo =
                                node.Attr("ReqNo"),

                            CompanyName =
                                node.Attr("CompanyName"),

                            WarehouseName =
                                node.Attr("WarehouseName"),

                            Status =
                                node.Attr("Status"),

                            CreatedBy =
                                node.Attr("CreatedBy"),

                            ReqDate =
                                Convert.ToDateTime(
                                    node.Attr("ReqDate")),

                            CreationDate =
                                Convert.ToDateTime(
                                    node.Attr("CreationDate"))
                        });
                }
            }

            Session["ReqReportData"] =
                model.Data;

            Session["ReqReportFilter"] =
                model;

            return View(
                "~/Views/Report/RequisitionReport.cshtml",
                model);
        }
    }
}