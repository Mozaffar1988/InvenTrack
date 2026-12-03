using System;
using InvenTrack.Extensions;
using InvenTrack.Services;
using System.Collections.Generic;
using System.Data;
using System.Data.SqlClient;
using System.Globalization;
using System.Linq;
using System.Web.Mvc;
using Newtonsoft.Json;
using InvenTrack.Models.Inventory;

namespace InvenTrack.Controllers
{
    /// <summary>
    /// Inventory module: Work Order, Material Requisition, Stock Issue, Ledger, Summary,
    /// Transfer, Adjustment, Physical Verification, Valuation, Low Stock, Dashboard.
    /// All writes go through stored procedures in Database/Inventory_Schema.sql.
    /// </summary>
    public class InventoryController : BaseController
    {
        #region data helpers

        private static SqlParameter P(string name, object value)
        {
            return new SqlParameter(name, value ?? DBNull.Value);
        }

        private DataTable Query(string sql, params SqlParameter[] ps)
        {
            using (var con = new SqlConnection(connectionString))
            using (var cmd = new SqlCommand(sql, con))
            using (var da = new SqlDataAdapter(cmd))
            {
                cmd.CommandTimeout = 60;
                if (ps != null) cmd.Parameters.AddRange(ps);
                var dt = new DataTable();
                da.Fill(dt);
                return dt;
            }
        }

        private DataSet ProcSet(string proc, params SqlParameter[] ps)
        {
            using (var con = new SqlConnection(connectionString))
            using (var cmd = new SqlCommand(proc, con) { CommandType = CommandType.StoredProcedure, CommandTimeout = 90 })
            using (var da = new SqlDataAdapter(cmd))
            {
                if (ps != null) cmd.Parameters.AddRange(ps);
                var ds = new DataSet();
                da.Fill(ds);
                return ds;
            }
        }

        private DataTable Proc(string proc, params SqlParameter[] ps)
        {
            var ds = ProcSet(proc, ps);
            return ds.Tables.Count > 0 ? ds.Tables[0] : new DataTable();
        }

        private List<Opt> Opts(string sql, string valueCol, string textCol, string extraCol = null)
        {
            return Query(sql).Rows.Cast<DataRow>().Select(r => new Opt
            {
                Value = Convert.ToString(r[valueCol]),
                Text = Convert.ToString(r[textCol]),
                Extra = extraCol == null ? null : Convert.ToString(r[extraCol])
            }).ToList();
        }

        private List<Opt> Warehouses(bool withAll)
        {
            var l = Opts("SELECT ID, WarehouseName FROM Warehouse_Setup WHERE ISNULL(Status,1)=1 ORDER BY WarehouseName", "ID", "WarehouseName");
            if (withAll) l.Insert(0, new Opt { Value = "", Text = "-- All --" });
            else l.Insert(0, new Opt { Value = "", Text = "-- Select --" });
            return l;
        }

        private List<Opt> ItemOptions(bool blank)
        {
            var l = Opts(@"SELECT i.ID, i.ItemCode + ' - ' + i.ItemName AS Txt, ISNULL(u.UnitName,'') AS UnitName
                           FROM Item_Setup i LEFT JOIN Item_Unit u ON u.Id = i.UnitID
                           WHERE ISNULL(i.Status,1)=1 ORDER BY i.ItemName", "ID", "Txt", "UnitName");
            if (blank) l.Insert(0, new Opt { Value = "", Text = "-- Select item --" });
            return l;
        }

        private List<Opt> Categories()
        {
            var l = Opts("SELECT ID, CategoryName FROM Item_Category WHERE ISNULL(Status,1)=1 ORDER BY CategoryName", "ID", "CategoryName");
            l.Insert(0, new Opt { Value = "", Text = "-- All --" });
            return l;
        }

        private List<Opt> WorkOrderOptions(bool openOnly)
        {
            var l = Opts("SELECT WorkOrderID, WONo + ' - ' + ProductName AS Txt FROM INV_WorkOrder " +
                         (openOnly ? "WHERE Status IN ('Planned','Released','InProgress') " : "") + "ORDER BY WorkOrderID DESC",
                         "WorkOrderID", "Txt");
            l.Insert(0, new Opt { Value = "", Text = "-- None --" });
            return l;
        }

        private static List<Opt> Plain(params string[] values)
        {
            return values.Select(v => new Opt { Value = v, Text = string.IsNullOrEmpty(v) ? "-- All --" : v }).ToList();
        }

        private static DateTime? D(string s)
        {
            DateTime d;
            return DateTime.TryParse(s, CultureInfo.InvariantCulture, DateTimeStyles.None, out d) ? (DateTime?)d : null;
        }

        private static int? I(string s)
        {
            int i;
            return int.TryParse(s, out i) && i > 0 ? (int?)i : null;
        }

        private static string DS(object v)
        {
            return v == null || v == DBNull.Value ? "" : Convert.ToDateTime(v).ToString("yyyy-MM-dd");
        }

        private static string S(DataRow r, string col)
        {
            return r[col] == DBNull.Value ? "" : Convert.ToString(r[col]);
        }

        private static decimal? Dec(DataRow r, string col)
        {
            return r[col] == DBNull.Value ? (decimal?)null : Convert.ToDecimal(r[col]);
        }

        private static DataTable ToTable(IEnumerable<LineDto> lines)
        {
            var dt = new DataTable();
            dt.Columns.Add("ItemID", typeof(int));
            dt.Columns.Add("UnitID", typeof(int));
            dt.Columns.Add("Qty", typeof(decimal));
            dt.Columns.Add("Rate", typeof(decimal));
            dt.Columns.Add("Remarks", typeof(string));
            dt.Columns.Add("RefID", typeof(long));
            foreach (var l in lines ?? new List<LineDto>())
            {
                dt.Rows.Add(l.ItemID, DBNull.Value, l.Qty,
                    l.Rate.HasValue ? (object)l.Rate.Value : DBNull.Value,
                    string.IsNullOrWhiteSpace(l.Remarks) ? (object)DBNull.Value : l.Remarks,
                    l.RefID.HasValue ? (object)l.RefID.Value : DBNull.Value);
            }
            return dt;
        }

        private long ExecSave(string proc, List<SqlParameter> ps, List<LineDto> lines)
        {
            using (var con = new SqlConnection(connectionString))
            using (var cmd = new SqlCommand(proc, con) { CommandType = CommandType.StoredProcedure, CommandTimeout = 90 })
            {
                cmd.Parameters.AddRange(ps.ToArray());
                var tvp = cmd.Parameters.Add("@Lines", SqlDbType.Structured);
                tvp.TypeName = "dbo.INV_LineType";
                tvp.Value = ToTable(lines);
                var o = cmd.Parameters.Add("@NewID", SqlDbType.BigInt);
                o.Direction = ParameterDirection.Output;
                con.Open();
                cmd.ExecuteNonQuery();
                return Convert.ToInt64(o.Value);
            }
        }

        private JsonResult JOk(string msg, long id, string redirect)
        {
            return Json(new { ok = true, message = msg, id = id, redirect = redirect });
        }

        private JsonResult JFail(Exception ex)
        {
            string msg = ErrorHelper.Friendly(ex, "save");
            return Json(new { ok = false, message = msg });
        }

        private DocDto Parse(string model)
        {
            var dto = JsonConvert.DeserializeObject<DocDto>(model ?? "{}");
            if (dto == null) throw new Exception("Invalid request.");
            return dto;
        }

        private static string Money(decimal v) { return v.ToString("N2", CultureInfo.InvariantCulture); }

        #endregion

        public ActionResult Index() { return RedirectToAction("Dashboard"); }

        // =====================================================================
        // 12. DASHBOARD
        // =====================================================================
        public ActionResult Dashboard()
        {
            try { return View("Dashboard", ProcSet("USP_INV_Dashboard")); }
            catch (Exception ex) { ViewBag.Error = ErrorHelper.Friendly(ex, "load the dashboard"); return View("Dashboard", new DataSet()); }
        }

        // =====================================================================
        // 1. WORK ORDER / PRODUCTION PLANNING
        // =====================================================================
        public ActionResult WOList(string from, string to, string status, string search)
        {
            var p = new ReportPage
            {
                Title = "Work Orders / Production Plan",
                Action = "WOList",
                NewUrl = Url.Action("WO", new { id = 0 }),
                NewText = "New Work Order",
                IdColumn = "WorkOrderID",
                StatusColumn = "Status",
                HiddenColumns = new List<string> { "WorkOrderID" },
                LinkColumns = new Dictionary<string, string> { { "WONo", Url.Action("WO", new { id = "__ID__" }) } }
            };
            p.Filters.Add(new FilterField { Name = "from", Label = "From", Type = "date", Value = from });
            p.Filters.Add(new FilterField { Name = "to", Label = "To", Type = "date", Value = to });
            p.Filters.Add(new FilterField { Name = "status", Label = "Status", Type = "select", Value = status, Options = Plain("", "Planned", "Released", "InProgress", "Completed", "Cancelled") });
            p.Filters.Add(new FilterField { Name = "search", Label = "WO / Product", Type = "text", Value = search });
            try
            {
                p.Data = Query(@"SELECT w.WorkOrderID, w.WONo, w.WODate, w.ProductName, l.LineName AS ProductionLine, w.PlannedQty,
                                        w.StartDate, w.EndDate,
                                        (SELECT SUM(PlannedQty) FROM INV_WorkOrderMaterial m WHERE m.WorkOrderID=w.WorkOrderID) AS MaterialPlanned,
                                        (SELECT SUM(IssuedQty) FROM INV_WorkOrderMaterial m WHERE m.WorkOrderID=w.WorkOrderID) AS MaterialIssued,
                                        w.Status
                                 FROM INV_WorkOrder w LEFT JOIN MST_ProductionLine l ON l.LineID = w.LineID
                                 WHERE (@f IS NULL OR w.WODate >= @f) AND (@t IS NULL OR w.WODate < DATEADD(DAY,1,@t))
                                   AND (@s = '' OR w.Status = @s)
                                   AND (@q = '' OR w.WONo LIKE '%'+@q+'%' OR w.ProductName LIKE '%'+@q+'%')
                                 ORDER BY w.WorkOrderID DESC",
                    P("@f", D(from)), P("@t", D(to)), P("@s", status ?? ""), P("@q", search ?? ""));
            }
            catch (Exception ex) { p.Error = ErrorHelper.Friendly(ex, "load the report"); }
            return View("Report", p);
        }

        public ActionResult WO(long id = 0)
        {
            var page = new DocPage
            {
                Title = id > 0 ? "Work Order" : "New Work Order",
                DocType = "wo",
                Id = id,
                SaveUrl = Url.Action("SaveWO"),
                ListUrl = Url.Action("WOList"),
                QtyLabel = "Planned Qty",
                Info1Label = "Issued",
                Items = ItemOptions(true)
            };
            string status = "Planned", dt = DateTime.Today.ToString("yyyy-MM-dd"), prod = "", line = "", pq = "0", sd = "", ed = "", rem = "", no = "(auto)";
            if (id > 0)
            {
                var h = Query("SELECT * FROM INV_WorkOrder WHERE WorkOrderID=@id", P("@id", id));
                if (h.Rows.Count == 0) return HttpNotFound();
                var r = h.Rows[0];
                no = S(r, "WONo"); status = S(r, "Status"); dt = DS(r["WODate"]); prod = S(r, "ProductName"); line = S(r, "LineID");
                pq = Convert.ToDecimal(r["PlannedQty"]).ToString(CultureInfo.InvariantCulture);
                sd = DS(r["StartDate"]); ed = DS(r["EndDate"]); rem = S(r, "Remarks");
                foreach (DataRow m in Query(@"SELECT m.ItemID, i.ItemCode + ' - ' + i.ItemName AS ItemName, ISNULL(u.UnitName,'') AS UnitName, m.PlannedQty, m.IssuedQty, m.Remarks
                                              FROM INV_WorkOrderMaterial m JOIN Item_Setup i ON i.ID = m.ItemID LEFT JOIN Item_Unit u ON u.Id = m.UnitID
                                              WHERE m.WorkOrderID=@id ORDER BY m.ID", P("@id", id)).Rows)
                    page.Lines.Add(new LineVm { ItemID = Convert.ToInt32(m["ItemID"]), ItemName = S(m, "ItemName"), UnitName = S(m, "UnitName"), Qty = Convert.ToDecimal(m["PlannedQty"]), Info1 = Dec(m, "IssuedQty"), Remarks = S(m, "Remarks") });
            }
            page.DocNo = no; page.Status = status;
            page.ReadOnly = status == "Completed" || status == "Cancelled";
            var lines = Opts("SELECT LineID, LineName FROM MST_ProductionLine WHERE ISNULL(IsActive,1)=1 ORDER BY LineName", "LineID", "LineName");
            lines.Insert(0, new Opt { Value = "", Text = "-- None --" });
            page.Fields.Add(new DocField { Name = "DocNo", Label = "WO No", Type = "readonly", Value = no, Col = 2 });
            page.Fields.Add(new DocField { Name = "Date", Label = "WO Date", Type = "date", Value = dt, Required = true, Col = 2 });
            page.Fields.Add(new DocField { Name = "ProductName", Label = "Product / Job", Type = "text", Value = prod, Required = true, Col = 4 });
            page.Fields.Add(new DocField { Name = "LineID", Label = "Production Line", Type = "select", Value = line, Options = lines, Col = 2 });
            page.Fields.Add(new DocField { Name = "PlannedQty", Label = "Planned Output Qty", Type = "number", Value = pq, Col = 2 });
            page.Fields.Add(new DocField { Name = "StartDate", Label = "Start Date", Type = "date", Value = sd, Col = 2 });
            page.Fields.Add(new DocField { Name = "EndDate", Label = "End Date", Type = "date", Value = ed, Col = 2 });
            page.Fields.Add(new DocField { Name = "Status", Label = "Status", Type = "select", Value = status, Col = 2, Options = id > 0 ? Plain("Planned", "Released", "InProgress", "Completed", "Cancelled") : Plain("Planned", "Released") });
            page.Fields.Add(new DocField { Name = "Remarks", Label = "Remarks", Type = "text", Value = rem, Col = 6 });
            return View("Doc", page);
        }

        [HttpPost, ValidateAntiForgeryToken]
        public JsonResult SaveWO(string model)
        {
            try
            {
                var d = Parse(model);
                var ps = new List<SqlParameter> {
                    P("@WorkOrderID", d.Id), P("@WODate", d.Date), P("@ProductName", d.ProductName), P("@LineID", d.LineID),
                    P("@PlannedQty", d.PlannedQty), P("@StartDate", d.StartDate), P("@EndDate", d.EndDate),
                    P("@Status", string.IsNullOrEmpty(d.Status) ? "Planned" : d.Status), P("@Remarks", d.Remarks),
                    P("@UserID", UserID), P("@CompanyID", CompanyID) };
                long id = ExecSave("USP_INV_WO_Save", ps, d.Lines);
                return JOk("Work order saved.", id, Url.Action("WO", new { id = id }));
            }
            catch (Exception ex) { return JFail(ex); }
        }

        [HttpGet]
        public JsonResult WOLines(long id)
        {
            var dt = Query(@"SELECT m.ItemID, i.ItemCode + ' - ' + i.ItemName AS ItemName, ISNULL(u.UnitName,'') AS UnitName,
                                    m.PlannedQty - m.IssuedQty AS Pending,
                                    dbo.FN_INV_Stock(m.ItemID, @wh) AS Available
                             FROM INV_WorkOrderMaterial m JOIN Item_Setup i ON i.ID = m.ItemID LEFT JOIN Item_Unit u ON u.Id = m.UnitID
                             WHERE m.WorkOrderID=@id AND m.PlannedQty - m.IssuedQty > 0", P("@id", id), P("@wh", 0));
            return Json(new
            {
                ok = true,
                lines = dt.Rows.Cast<DataRow>().Select(r => new { ItemID = r["ItemID"], ItemName = S(r, "ItemName"), UnitName = S(r, "UnitName"), Qty = r["Pending"], Info1 = r["Pending"], Info2 = (object)null })
            }, JsonRequestBehavior.AllowGet);
        }

        // =====================================================================
        // 2. MATERIAL REQUISITION: create / save / edit / approval
        // =====================================================================
        public ActionResult MRList(string from, string to, string status, string warehouse)
        {
            var p = new ReportPage
            {
                Title = status == "Pending" ? "Material Requisition - Pending Approval" : "Material Requisitions",
                Action = "MRList",
                NewUrl = Url.Action("MR", new { id = 0 }),
                NewText = "New Requisition",
                IdColumn = "ID",
                StatusColumn = "Status",
                HiddenColumns = new List<string> { "ID" },
                LinkColumns = new Dictionary<string, string> { { "ReqNo", Url.Action("MR", new { id = "__ID__" }) } }
            };
            p.Filters.Add(new FilterField { Name = "from", Label = "From", Type = "date", Value = from });
            p.Filters.Add(new FilterField { Name = "to", Label = "To", Type = "date", Value = to });
            p.Filters.Add(new FilterField { Name = "status", Label = "Status", Type = "select", Value = status, Options = Plain("", "Pending", "Approved", "Rejected", "Partially Issued", "Issued") });
            p.Filters.Add(new FilterField { Name = "warehouse", Label = "Warehouse", Type = "select", Value = warehouse, Options = Warehouses(true) });
            try
            {
                p.Data = Query(@"SELECT r.ID, r.ReqNo, r.ReqDate, w.WarehouseName, wo.WONo AS WorkOrder,
                                        (SELECT COUNT(*) FROM RequisitionDetail d WHERE d.ReqID=r.ID) AS Items,
                                        u.FullName AS CreatedBy, r.Status, a.FullName AS ApprovedBy, r.ApprovalDate
                                 FROM Requisition r
                                 LEFT JOIN Warehouse_Setup w ON w.ID=r.WarehouseID
                                 LEFT JOIN INV_WorkOrder wo ON wo.WorkOrderID=r.WorkOrderID
                                 LEFT JOIN User_Setup u ON u.ID=r.CreatedBy
                                 LEFT JOIN User_Setup a ON a.ID=r.ApprovedBy
                                 WHERE r.ReqNo LIKE 'MR-%'   -- purchase requisitions (REQ-) are not store requisitions
                                   AND (@f IS NULL OR r.ReqDate >= @f) AND (@t IS NULL OR r.ReqDate < DATEADD(DAY,1,@t))
                                   AND (@s = '' OR r.Status = @s) AND (@w IS NULL OR r.WarehouseID = @w)
                                 ORDER BY r.ID DESC",
                    P("@f", D(from)), P("@t", D(to)), P("@s", status ?? ""), P("@w", I(warehouse)));
            }
            catch (Exception ex) { p.Error = ErrorHelper.Friendly(ex, "load the report"); }
            return View("Report", p);
        }

        public ActionResult MR(long id = 0)
        {
            var page = new DocPage
            {
                Title = id > 0 ? "Material Requisition" : "New Material Requisition",
                DocType = "mr",
                Id = id,
                SaveUrl = Url.Action("SaveMR"),
                ListUrl = Url.Action("MRList"),
                QtyLabel = "Required Qty",
                Info1Label = "Available",
                Info2Label = "Issued",
                StockWarehouseField = "WarehouseID",
                Items = ItemOptions(true)
            };
            string status = "Pending", no = "(auto)", dt = DateTime.Today.ToString("yyyy-MM-dd"), wh = "", wo = "", rem = "";
            if (id > 0)
            {
                var h = Query(@"SELECT r.*, u.FullName AS CreatorName, a.FullName AS ApproverName
                                FROM Requisition r LEFT JOIN User_Setup u ON u.ID=r.CreatedBy LEFT JOIN User_Setup a ON a.ID=r.ApprovedBy
                                WHERE r.ID=@id AND r.ReqNo LIKE 'MR-%'", P("@id", id));
                if (h.Rows.Count == 0) return HttpNotFound();
                var r = h.Rows[0];
                no = S(r, "ReqNo"); status = S(r, "Status"); dt = DS(r["ReqDate"]); wh = S(r, "WarehouseID"); wo = S(r, "WorkOrderID"); rem = S(r, "Remarks");
                int creator = r["CreatedBy"] == DBNull.Value ? 0 : Convert.ToInt32(r["CreatedBy"]);
                page.CanApprove = status == "Pending" && creator != UserID;
                if (status == "Pending" && creator == UserID) page.Note = "You created this requisition - another user must approve it.";
                if (status == "Approved" || status == "Rejected" || status == "Partially Issued" || status == "Issued")
                    page.ApprovalInfo = (status == "Rejected" ? "Rejected" : "Approved") + " by " + S(r, "ApproverName") + " on " + (r["ApprovalDate"] == DBNull.Value ? "" : Convert.ToDateTime(r["ApprovalDate"]).ToString("dd-MMM-yyyy HH:mm")) +
                                        (string.IsNullOrEmpty(S(r, "ApprovalRemarks")) ? "" : " - " + S(r, "ApprovalRemarks"));
                foreach (DataRow m in Query(@"SELECT d.ItemID, i.ItemCode + ' - ' + i.ItemName AS ItemName, ISNULL(u.UnitName,'') AS UnitName, d.Quantity, ISNULL(d.IssuedQty,0) AS IssuedQty, d.Remarks,
                                                     dbo.FN_INV_Stock(d.ItemID, @wh) AS Available
                                              FROM RequisitionDetail d JOIN Item_Setup i ON i.ID=d.ItemID LEFT JOIN Item_Unit u ON u.Id=d.UnitID
                                              WHERE d.ReqID=@id ORDER BY d.ID", P("@id", id), P("@wh", string.IsNullOrEmpty(wh) ? 0 : int.Parse(wh))).Rows)
                    page.Lines.Add(new LineVm { ItemID = Convert.ToInt32(m["ItemID"]), ItemName = S(m, "ItemName"), UnitName = S(m, "UnitName"), Qty = Convert.ToDecimal(m["Quantity"]), Info1 = Dec(m, "Available"), Info2 = Dec(m, "IssuedQty"), Remarks = S(m, "Remarks") });
            }
            page.DocNo = no; page.Status = status;
            page.ReadOnly = !(status == "Pending" || status == "Rejected");
            page.Fields.Add(new DocField { Name = "DocNo", Label = "MR No", Type = "readonly", Value = no, Col = 2 });
            page.Fields.Add(new DocField { Name = "Date", Label = "MR Date", Type = "date", Value = dt, Required = true, Col = 2 });
            page.Fields.Add(new DocField { Name = "WarehouseID", Label = "Request From Warehouse", Type = "select", Value = wh, Options = Warehouses(false), Required = true, Col = 3 });
            page.Fields.Add(new DocField { Name = "WorkOrderID", Label = "Work Order (optional)", Type = "select", Value = wo, Options = WorkOrderOptions(true), Col = 3 });
            page.Fields.Add(new DocField { Name = "Remarks", Label = "Remarks", Type = "text", Value = rem, Col = 12 });
            return View("Doc", page);
        }

        [HttpPost, ValidateAntiForgeryToken]
        public JsonResult SaveMR(string model)
        {
            try
            {
                var d = Parse(model);
                var ps = new List<SqlParameter> {
                    P("@ReqID", d.Id), P("@ReqDate", d.Date), P("@WarehouseID", d.WarehouseID), P("@WorkOrderID", d.WorkOrderID),
                    P("@Remarks", d.Remarks), P("@UserID", UserID), P("@CompanyID", CompanyID) };
                long id = ExecSave("USP_INV_MR_Save", ps, d.Lines);
                return JOk("Requisition saved.", id, Url.Action("MR", new { id = id }));
            }
            catch (Exception ex) { return JFail(ex); }
        }

        [HttpPost, ValidateAntiForgeryToken]
        public JsonResult ApproveMR(long id, string action, string remarks)
        {
            try
            {
                Query("EXEC USP_INV_MR_Approve @ReqID=@r, @Action=@a, @UserID=@u, @Remarks=@m",
                    P("@r", id), P("@a", action), P("@u", UserID), P("@m", remarks));
                return JOk("Requisition " + (action ?? "").ToLower() + ".", id, Url.Action("MR", new { id = id }));
            }
            catch (Exception ex) { return JFail(ex); }
        }

        [HttpGet]
        public JsonResult MRLines(long id)
        {
            var h = Query("SELECT WarehouseID, WorkOrderID, Status FROM Requisition WHERE ID=@id AND ReqNo LIKE 'MR-%'", P("@id", id));
            if (h.Rows.Count == 0) return Json(new { ok = false, message = "Requisition not found." }, JsonRequestBehavior.AllowGet);
            int wh = h.Rows[0]["WarehouseID"] == DBNull.Value ? 0 : Convert.ToInt32(h.Rows[0]["WarehouseID"]);
            var dt = Query(@"SELECT d.ID AS RefID, d.ItemID, i.ItemCode + ' - ' + i.ItemName AS ItemName, ISNULL(u.UnitName,'') AS UnitName,
                                    d.Quantity - ISNULL(d.IssuedQty,0) AS Pending, dbo.FN_INV_Stock(d.ItemID, @wh) AS Available
                             FROM RequisitionDetail d JOIN Item_Setup i ON i.ID=d.ItemID LEFT JOIN Item_Unit u ON u.Id=d.UnitID
                             WHERE d.ReqID=@id AND d.Quantity - ISNULL(d.IssuedQty,0) > 0 ORDER BY d.ID", P("@id", id), P("@wh", wh));
            return Json(new
            {
                ok = true,
                warehouseId = wh,
                workOrderId = h.Rows[0]["WorkOrderID"] == DBNull.Value ? null : h.Rows[0]["WorkOrderID"],
                lines = dt.Rows.Cast<DataRow>().Select(r => new
                {
                    RefID = r["RefID"], ItemID = r["ItemID"], ItemName = S(r, "ItemName"), UnitName = S(r, "UnitName"),
                    Qty = Math.Min(Convert.ToDecimal(r["Pending"]), Math.Max(0, Convert.ToDecimal(r["Available"]))),
                    Info1 = r["Pending"], Info2 = r["Available"]
                })
            }, JsonRequestBehavior.AllowGet);
        }

        // =====================================================================
        // 3. MATERIAL REQUISITION REPORT
        // =====================================================================
        public ActionResult MRReport(string from, string to, string status, string warehouse, string workOrder)
        {
            if (from == null) from = new DateTime(DateTime.Today.Year, DateTime.Today.Month, 1).ToString("yyyy-MM-dd");
            if (to == null) to = DateTime.Today.ToString("yyyy-MM-dd");
            var p = new ReportPage { Title = "Material Requisition Report", Action = "MRReport", StatusColumn = "Status", IdColumn = "ReqID", HiddenColumns = new List<string> { "ReqID" },
                TotalColumns = new List<string> { "ReqQty", "IssuedQty", "BalanceQty" },
                LinkColumns = new Dictionary<string, string> { { "ReqNo", Url.Action("MR", new { id = "__ID__" }) } } };
            p.Filters.Add(new FilterField { Name = "from", Label = "From", Type = "date", Value = from });
            p.Filters.Add(new FilterField { Name = "to", Label = "To", Type = "date", Value = to });
            p.Filters.Add(new FilterField { Name = "status", Label = "Status", Type = "select", Value = status, Options = Plain("", "Pending", "Approved", "Rejected", "Partially Issued", "Issued") });
            p.Filters.Add(new FilterField { Name = "warehouse", Label = "Warehouse", Type = "select", Value = warehouse, Options = Warehouses(true) });
            var wos = WorkOrderOptions(false); wos[0].Text = "-- All --";
            p.Filters.Add(new FilterField { Name = "workOrder", Label = "Work Order", Type = "select", Value = workOrder, Options = wos });
            try
            {
                p.Data = Proc("USP_INV_MR_Report", P("@FromDate", D(from)), P("@ToDate", D(to)), P("@Status", status ?? ""),
                              P("@WarehouseID", I(warehouse)), P("@WorkOrderID", I(workOrder)));
            }
            catch (Exception ex) { p.Error = ErrorHelper.Friendly(ex, "load the report"); }
            return View("Report", p);
        }

        // =====================================================================
        // 4. STOCK ISSUE (against MR / Work Order / direct)
        // =====================================================================
        public ActionResult IssueList(string from, string to, string warehouse)
        {
            var p = new ReportPage { Title = "Stock Issues", Action = "IssueList", NewUrl = Url.Action("Issue", new { id = 0 }), NewText = "New Stock Issue",
                IdColumn = "IssueID", HiddenColumns = new List<string> { "IssueID" }, TotalColumns = new List<string> { "Amount" },
                LinkColumns = new Dictionary<string, string> { { "IssueNo", Url.Action("Issue", new { id = "__ID__" }) } } };
            p.Filters.Add(new FilterField { Name = "from", Label = "From", Type = "date", Value = from });
            p.Filters.Add(new FilterField { Name = "to", Label = "To", Type = "date", Value = to });
            p.Filters.Add(new FilterField { Name = "warehouse", Label = "Warehouse", Type = "select", Value = warehouse, Options = Warehouses(true) });
            try
            {
                p.Data = Query(@"SELECT s.IssueID, s.IssueNo, s.IssueDate, w.WarehouseName, r.ReqNo AS Requisition, wo.WONo AS WorkOrder, s.IssuedTo,
                                        (SELECT COUNT(*) FROM INV_StockIssueDetail d WHERE d.IssueID=s.IssueID) AS Items,
                                        (SELECT SUM(Amount) FROM INV_StockIssueDetail d WHERE d.IssueID=s.IssueID) AS Amount
                                 FROM INV_StockIssue s LEFT JOIN Warehouse_Setup w ON w.ID=s.WarehouseID
                                 LEFT JOIN Requisition r ON r.ID=s.ReqID LEFT JOIN INV_WorkOrder wo ON wo.WorkOrderID=s.WorkOrderID
                                 WHERE (@f IS NULL OR s.IssueDate >= @f) AND (@t IS NULL OR s.IssueDate < DATEADD(DAY,1,@t)) AND (@w IS NULL OR s.WarehouseID=@w)
                                 ORDER BY s.IssueID DESC", P("@f", D(from)), P("@t", D(to)), P("@w", I(warehouse)));
            }
            catch (Exception ex) { p.Error = ErrorHelper.Friendly(ex, "load the report"); }
            return View("Report", p);
        }

        public ActionResult Issue(long id = 0, long? req = null)
        {
            var page = new DocPage
            {
                Title = id > 0 ? "Stock Issue" : "New Stock Issue",
                DocType = "issue",
                Id = id,
                SaveUrl = Url.Action("SaveIssue"),
                ListUrl = Url.Action("IssueList"),
                QtyLabel = "Issue Qty",
                Info1Label = "Pending",
                Info2Label = "Available",
                StockWarehouseField = "WarehouseID",
                Items = ItemOptions(true),
                ReadOnly = id > 0
            };
            string no = "(auto)", dt = DateTime.Today.ToString("yyyy-MM-dd"), wh = "", wo = "", rq = req.HasValue ? req.Value.ToString() : "", to = "", rem = "";
            var reqOpts = Opts(@"SELECT r.ID, r.ReqNo + ' - ' + ISNULL(w.WarehouseName,'') AS Txt FROM Requisition r LEFT JOIN Warehouse_Setup w ON w.ID=r.WarehouseID
                                 WHERE r.Status IN ('Approved','Partially Issued') AND r.ReqNo LIKE 'MR-%' ORDER BY r.ID DESC", "ID", "Txt");
            if (id > 0)
            {
                var h = Query("SELECT * FROM INV_StockIssue WHERE IssueID=@id", P("@id", id));
                if (h.Rows.Count == 0) return HttpNotFound();
                var r = h.Rows[0];
                no = S(r, "IssueNo"); dt = DS(r["IssueDate"]); wh = S(r, "WarehouseID"); wo = S(r, "WorkOrderID"); rq = S(r, "ReqID"); to = S(r, "IssuedTo"); rem = S(r, "Remarks");
                if (!string.IsNullOrEmpty(rq) && reqOpts.All(o => o.Value != rq))
                    reqOpts.AddRange(Opts("SELECT ID, ReqNo AS Txt FROM Requisition WHERE ID=" + long.Parse(rq), "ID", "Txt"));
                page.Info1Label = "Rate"; page.Info2Label = "Amount";
                foreach (DataRow m in Query(@"SELECT d.ItemID, i.ItemCode + ' - ' + i.ItemName AS ItemName, ISNULL(u.UnitName,'') AS UnitName, d.IssueQty, d.Rate, d.Amount, d.Remarks
                                              FROM INV_StockIssueDetail d JOIN Item_Setup i ON i.ID=d.ItemID LEFT JOIN Item_Unit u ON u.Id=d.UnitID WHERE d.IssueID=@id ORDER BY d.ID", P("@id", id)).Rows)
                    page.Lines.Add(new LineVm { ItemID = Convert.ToInt32(m["ItemID"]), ItemName = S(m, "ItemName"), UnitName = S(m, "UnitName"), Qty = Convert.ToDecimal(m["IssueQty"]), Info1 = Dec(m, "Rate"), Info2 = Dec(m, "Amount"), Remarks = S(m, "Remarks") });
            }
            reqOpts.Insert(0, new Opt { Value = "", Text = "-- Direct issue (no MR) --" });
            page.DocNo = no;
            page.Fields.Add(new DocField { Name = "DocNo", Label = "Issue No", Type = "readonly", Value = no, Col = 2 });
            page.Fields.Add(new DocField { Name = "Date", Label = "Issue Date", Type = "date", Value = dt, Required = true, Col = 2 });
            page.Fields.Add(new DocField { Name = "ReqID", Label = "Against Requisition (MR)", Type = "select", Value = rq, Options = reqOpts, Col = 4 });
            page.Fields.Add(new DocField { Name = "WarehouseID", Label = "Issue From Warehouse", Type = "select", Value = wh, Options = Warehouses(false), Required = true, Col = 4 });
            page.Fields.Add(new DocField { Name = "WorkOrderID", Label = "Work Order", Type = "select", Value = wo, Options = WorkOrderOptions(id == 0), Col = 4 });
            page.Fields.Add(new DocField { Name = "IssuedTo", Label = "Issued To", Type = "text", Value = to, Col = 4 });
            page.Fields.Add(new DocField { Name = "Remarks", Label = "Remarks", Type = "text", Value = rem, Col = 4 });
            return View("Doc", page);
        }

        [HttpPost, ValidateAntiForgeryToken]
        public JsonResult SaveIssue(string model)
        {
            try
            {
                var d = Parse(model);
                var ps = new List<SqlParameter> {
                    P("@IssueDate", d.Date), P("@WarehouseID", d.WarehouseID), P("@ReqID", d.ReqID), P("@WorkOrderID", d.WorkOrderID),
                    P("@IssuedTo", d.IssuedTo), P("@Remarks", d.Remarks), P("@UserID", UserID), P("@CompanyID", CompanyID) };
                long id = ExecSave("USP_INV_Issue_Save", ps, d.Lines);
                return JOk("Stock issued successfully.", id, Url.Action("Issue", new { id = id }));
            }
            catch (Exception ex) { return JFail(ex); }
        }

        // =====================================================================
        // 5. STOCK LEDGER
        // =====================================================================
        public ActionResult Ledger(string item, string warehouse, string from, string to)
        {
            if (from == null) from = new DateTime(DateTime.Today.Year, DateTime.Today.Month, 1).ToString("yyyy-MM-dd");
            if (to == null) to = DateTime.Today.ToString("yyyy-MM-dd");
            var p = new ReportPage { Title = "Stock Ledger", Action = "Ledger", HiddenColumns = new List<string> { "StockTransactionID", "SortOrd" } };
            var items = ItemOptions(true);
            p.Filters.Add(new FilterField { Name = "item", Label = "Item", Type = "select", Value = item, Options = items });
            p.Filters.Add(new FilterField { Name = "warehouse", Label = "Warehouse", Type = "select", Value = warehouse, Options = Warehouses(true) });
            p.Filters.Add(new FilterField { Name = "from", Label = "From", Type = "date", Value = from });
            p.Filters.Add(new FilterField { Name = "to", Label = "To", Type = "date", Value = to });
            if (I(item) == null) { p.Subtitle = "Select an item to see its ledger."; return View("Report", p); }
            try
            {
                p.Data = Proc("USP_INV_StockLedger", P("@ItemID", I(item)), P("@WarehouseID", I(warehouse)),
                              P("@FromDate", D(from) ?? DateTime.Today), P("@ToDate", D(to) ?? DateTime.Today));
            }
            catch (Exception ex) { p.Error = ErrorHelper.Friendly(ex, "load the report"); }
            return View("Report", p);
        }

        // =====================================================================
        // 6. STOCK SUMMARY
        // =====================================================================
        public ActionResult StockSummary(string warehouse, string category, string search, string hideZero)
        {
            var p = new ReportPage { Title = "Stock Summary", Action = "StockSummary", HiddenColumns = new List<string> { "ItemID" },
                TotalColumns = new List<string> { "StockValue" } };
            p.Filters.Add(new FilterField { Name = "warehouse", Label = "Warehouse", Type = "select", Value = warehouse, Options = Warehouses(true) });
            p.Filters.Add(new FilterField { Name = "category", Label = "Category", Type = "select", Value = category, Options = Categories() });
            p.Filters.Add(new FilterField { Name = "search", Label = "Item", Type = "text", Value = search });
            p.Filters.Add(new FilterField { Name = "hideZero", Label = "Hide zero stock", Type = "checkbox", Value = hideZero });
            try
            {
                p.Data = Proc("USP_INV_StockSummary", P("@WarehouseID", I(warehouse)), P("@CategoryID", I(category)), P("@Search", search ?? ""), P("@HideZero", hideZero == "true" || hideZero == "on" ? 1 : 0));
            }
            catch (Exception ex) { p.Error = ErrorHelper.Friendly(ex, "load the report"); }
            return View("Report", p);
        }

        // =====================================================================
        // 7. STOCK TRANSFER
        // =====================================================================
        public ActionResult TransferList(string from, string to)
        {
            var p = new ReportPage { Title = "Stock Transfers", Action = "TransferList", NewUrl = Url.Action("Transfer", new { id = 0 }), NewText = "New Transfer",
                IdColumn = "TransferID", HiddenColumns = new List<string> { "TransferID" },
                LinkColumns = new Dictionary<string, string> { { "TransferNo", Url.Action("Transfer", new { id = "__ID__" }) } } };
            p.Filters.Add(new FilterField { Name = "from", Label = "From", Type = "date", Value = from });
            p.Filters.Add(new FilterField { Name = "to", Label = "To", Type = "date", Value = to });
            try
            {
                p.Data = Query(@"SELECT t.TransferID, t.TransferNo, t.TransferDate, f.WarehouseName AS FromWarehouse, w.WarehouseName AS ToWarehouse,
                                        (SELECT COUNT(*) FROM INV_StockTransferDetail d WHERE d.TransferID=t.TransferID) AS Items, t.Remarks
                                 FROM INV_StockTransfer t LEFT JOIN Warehouse_Setup f ON f.ID=t.FromWarehouseID LEFT JOIN Warehouse_Setup w ON w.ID=t.ToWarehouseID
                                 WHERE (@f IS NULL OR t.TransferDate >= @f) AND (@t IS NULL OR t.TransferDate < DATEADD(DAY,1,@t))
                                 ORDER BY t.TransferID DESC", P("@f", D(from)), P("@t", D(to)));
            }
            catch (Exception ex) { p.Error = ErrorHelper.Friendly(ex, "load the report"); }
            return View("Report", p);
        }

        public ActionResult Transfer(long id = 0)
        {
            var page = new DocPage { Title = id > 0 ? "Stock Transfer" : "New Stock Transfer", DocType = "transfer", Id = id, SaveUrl = Url.Action("SaveTransfer"), ListUrl = Url.Action("TransferList"),
                QtyLabel = "Transfer Qty", Info1Label = id > 0 ? null : "Available", StockWarehouseField = "WarehouseID", Items = ItemOptions(true), ReadOnly = id > 0 };
            string no = "(auto)", dt = DateTime.Today.ToString("yyyy-MM-dd"), f = "", t = "", rem = "";
            if (id > 0)
            {
                var h = Query("SELECT * FROM INV_StockTransfer WHERE TransferID=@id", P("@id", id));
                if (h.Rows.Count == 0) return HttpNotFound();
                var r = h.Rows[0];
                no = S(r, "TransferNo"); dt = DS(r["TransferDate"]); f = S(r, "FromWarehouseID"); t = S(r, "ToWarehouseID"); rem = S(r, "Remarks");
                foreach (DataRow m in Query(@"SELECT d.ItemID, i.ItemCode + ' - ' + i.ItemName AS ItemName, ISNULL(u.UnitName,'') AS UnitName, d.Qty, d.Remarks
                                              FROM INV_StockTransferDetail d JOIN Item_Setup i ON i.ID=d.ItemID LEFT JOIN Item_Unit u ON u.Id=d.UnitID WHERE d.TransferID=@id ORDER BY d.ID", P("@id", id)).Rows)
                    page.Lines.Add(new LineVm { ItemID = Convert.ToInt32(m["ItemID"]), ItemName = S(m, "ItemName"), UnitName = S(m, "UnitName"), Qty = Convert.ToDecimal(m["Qty"]), Remarks = S(m, "Remarks") });
            }
            page.DocNo = no;
            page.Fields.Add(new DocField { Name = "DocNo", Label = "Transfer No", Type = "readonly", Value = no, Col = 2 });
            page.Fields.Add(new DocField { Name = "Date", Label = "Transfer Date", Type = "date", Value = dt, Required = true, Col = 2 });
            page.Fields.Add(new DocField { Name = "WarehouseID", Label = "From Warehouse", Type = "select", Value = f, Options = Warehouses(false), Required = true, Col = 3 });
            page.Fields.Add(new DocField { Name = "ToWarehouseID", Label = "To Warehouse", Type = "select", Value = t, Options = Warehouses(false), Required = true, Col = 3 });
            page.Fields.Add(new DocField { Name = "Remarks", Label = "Remarks", Type = "text", Value = rem, Col = 12 });
            return View("Doc", page);
        }

        [HttpPost, ValidateAntiForgeryToken]
        public JsonResult SaveTransfer(string model)
        {
            try
            {
                var d = Parse(model);
                var ps = new List<SqlParameter> {
                    P("@TransferDate", d.Date), P("@FromWarehouseID", d.WarehouseID), P("@ToWarehouseID", d.ToWarehouseID),
                    P("@Remarks", d.Remarks), P("@UserID", UserID), P("@CompanyID", CompanyID) };
                long id = ExecSave("USP_INV_Transfer_Save", ps, d.Lines);
                return JOk("Stock transferred successfully.", id, Url.Action("Transfer", new { id = id }));
            }
            catch (Exception ex) { return JFail(ex); }
        }

        // =====================================================================
        // 8. STOCK ADJUSTMENT
        // =====================================================================
        public ActionResult AdjustmentList(string from, string to, string warehouse)
        {
            var p = new ReportPage { Title = "Stock Adjustments", Action = "AdjustmentList", NewUrl = Url.Action("Adjustment", new { id = 0 }), NewText = "New Adjustment",
                IdColumn = "AdjID", HiddenColumns = new List<string> { "AdjID" },
                LinkColumns = new Dictionary<string, string> { { "AdjNo", Url.Action("Adjustment", new { id = "__ID__" }) } } };
            p.Filters.Add(new FilterField { Name = "from", Label = "From", Type = "date", Value = from });
            p.Filters.Add(new FilterField { Name = "to", Label = "To", Type = "date", Value = to });
            p.Filters.Add(new FilterField { Name = "warehouse", Label = "Warehouse", Type = "select", Value = warehouse, Options = Warehouses(true) });
            try
            {
                p.Data = Query(@"SELECT a.AdjID, a.AdjNo, a.AdjDate, w.WarehouseName, a.Reason, pv.PVNo AS Verification,
                                        (SELECT COUNT(*) FROM INV_StockAdjustmentDetail d WHERE d.AdjID=a.AdjID) AS Items,
                                        (SELECT SUM(AdjQty*Rate) FROM INV_StockAdjustmentDetail d WHERE d.AdjID=a.AdjID) AS NetValue
                                 FROM INV_StockAdjustment a LEFT JOIN Warehouse_Setup w ON w.ID=a.WarehouseID LEFT JOIN INV_PhysicalVerification pv ON pv.PVID=a.PVID
                                 WHERE (@f IS NULL OR a.AdjDate >= @f) AND (@t IS NULL OR a.AdjDate < DATEADD(DAY,1,@t)) AND (@w IS NULL OR a.WarehouseID=@w)
                                 ORDER BY a.AdjID DESC", P("@f", D(from)), P("@t", D(to)), P("@w", I(warehouse)));
            }
            catch (Exception ex) { p.Error = ErrorHelper.Friendly(ex, "load the report"); }
            return View("Report", p);
        }

        public ActionResult Adjustment(long id = 0)
        {
            var page = new DocPage { Title = id > 0 ? "Stock Adjustment" : "New Stock Adjustment", DocType = "adjustment", Id = id, SaveUrl = Url.Action("SaveAdjustment"), ListUrl = Url.Action("AdjustmentList"),
                QtyLabel = "Adjust Qty (+/-)", Info1Label = id > 0 ? null : "Available", StockWarehouseField = "WarehouseID", AllowNegative = true, ShowRate = true,
                Note = id > 0 ? null : "Use a positive quantity to increase stock and a negative quantity to reduce it. Rate is used for increases only (blank = average rate).",
                Items = ItemOptions(true), ReadOnly = id > 0 };
            string no = "(auto)", dt = DateTime.Today.ToString("yyyy-MM-dd"), wh = "", reason = "", rem = "";
            if (id > 0)
            {
                var h = Query("SELECT * FROM INV_StockAdjustment WHERE AdjID=@id", P("@id", id));
                if (h.Rows.Count == 0) return HttpNotFound();
                var r = h.Rows[0];
                no = S(r, "AdjNo"); dt = DS(r["AdjDate"]); wh = S(r, "WarehouseID"); reason = S(r, "Reason"); rem = S(r, "Remarks");
                foreach (DataRow m in Query(@"SELECT d.ItemID, i.ItemCode + ' - ' + i.ItemName AS ItemName, ISNULL(u.UnitName,'') AS UnitName, d.AdjQty, d.Rate, d.Remarks
                                              FROM INV_StockAdjustmentDetail d JOIN Item_Setup i ON i.ID=d.ItemID LEFT JOIN Item_Unit u ON u.Id=d.UnitID WHERE d.AdjID=@id ORDER BY d.ID", P("@id", id)).Rows)
                    page.Lines.Add(new LineVm { ItemID = Convert.ToInt32(m["ItemID"]), ItemName = S(m, "ItemName"), UnitName = S(m, "UnitName"), Qty = Convert.ToDecimal(m["AdjQty"]), Rate = Dec(m, "Rate"), Remarks = S(m, "Remarks") });
            }
            page.DocNo = no;
            var reasons = new List<Opt>(Plain("Damage", "Loss / Theft", "Found / Excess", "Opening Stock", "Expired", "Correction", "Physical Verification", "Other"));
            reasons.Insert(0, new Opt { Value = "", Text = "-- Select reason --" });
            if (!string.IsNullOrEmpty(reason) && reasons.All(o => o.Value != reason)) reasons.Add(new Opt { Value = reason, Text = reason });
            page.Fields.Add(new DocField { Name = "DocNo", Label = "Adjustment No", Type = "readonly", Value = no, Col = 2 });
            page.Fields.Add(new DocField { Name = "Date", Label = "Date", Type = "date", Value = dt, Required = true, Col = 2 });
            page.Fields.Add(new DocField { Name = "WarehouseID", Label = "Warehouse", Type = "select", Value = wh, Options = Warehouses(false), Required = true, Col = 3 });
            page.Fields.Add(new DocField { Name = "Reason", Label = "Reason", Type = "select", Value = reason, Options = reasons, Required = true, Col = 3 });
            page.Fields.Add(new DocField { Name = "Remarks", Label = "Remarks", Type = "text", Value = rem, Col = 12 });
            return View("Doc", page);
        }

        [HttpPost, ValidateAntiForgeryToken]
        public JsonResult SaveAdjustment(string model)
        {
            try
            {
                var d = Parse(model);
                var ps = new List<SqlParameter> {
                    P("@AdjDate", d.Date), P("@WarehouseID", d.WarehouseID), P("@Reason", d.Reason), P("@PVID", null),
                    P("@Remarks", d.Remarks), P("@UserID", UserID), P("@CompanyID", CompanyID) };
                long id = ExecSave("USP_INV_Adjustment_Save", ps, d.Lines);
                return JOk("Stock adjustment posted.", id, Url.Action("Adjustment", new { id = id }));
            }
            catch (Exception ex) { return JFail(ex); }
        }

        // =====================================================================
        // 9. PHYSICAL STOCK VERIFICATION
        // =====================================================================
        public ActionResult PVList(string from, string to, string status)
        {
            var p = new ReportPage { Title = "Physical Stock Verification", Action = "PVList", NewUrl = Url.Action("PV", new { id = 0 }), NewText = "New Verification",
                IdColumn = "PVID", StatusColumn = "Status", HiddenColumns = new List<string> { "PVID" },
                LinkColumns = new Dictionary<string, string> { { "PVNo", Url.Action("PV", new { id = "__ID__" }) } } };
            p.Filters.Add(new FilterField { Name = "from", Label = "From", Type = "date", Value = from });
            p.Filters.Add(new FilterField { Name = "to", Label = "To", Type = "date", Value = to });
            p.Filters.Add(new FilterField { Name = "status", Label = "Status", Type = "select", Value = status, Options = Plain("", "Draft", "Posted") });
            try
            {
                p.Data = Query(@"SELECT v.PVID, v.PVNo, v.PVDate, w.WarehouseName,
                                        (SELECT COUNT(*) FROM INV_PhysicalVerificationDetail d WHERE d.PVID=v.PVID) AS Items,
                                        (SELECT COUNT(*) FROM INV_PhysicalVerificationDetail d WHERE d.PVID=v.PVID AND d.PhysicalQty<>d.SystemQty) AS Mismatches,
                                        v.Status, a.AdjNo AS Adjustment
                                 FROM INV_PhysicalVerification v LEFT JOIN Warehouse_Setup w ON w.ID=v.WarehouseID LEFT JOIN INV_StockAdjustment a ON a.AdjID=v.AdjID
                                 WHERE (@f IS NULL OR v.PVDate >= @f) AND (@t IS NULL OR v.PVDate < DATEADD(DAY,1,@t)) AND (@s='' OR v.Status=@s)
                                 ORDER BY v.PVID DESC", P("@f", D(from)), P("@t", D(to)), P("@s", status ?? ""));
            }
            catch (Exception ex) { p.Error = ErrorHelper.Friendly(ex, "load the report"); }
            return View("Report", p);
        }

        public ActionResult PV(long id = 0)
        {
            var page = new DocPage { Title = id > 0 ? "Physical Stock Verification" : "New Physical Verification", DocType = "pv", Id = id, SaveUrl = Url.Action("SavePV"), ListUrl = Url.Action("PVList"),
                QtyLabel = "Physical Qty", Info1Label = "System Qty", Info2Label = "Difference", StockWarehouseField = "WarehouseID", AllowZero = true,
                CanLoadWarehouseItems = true, Items = ItemOptions(true),
                Note = "Count the stock, enter physical quantities and save. Posting creates a stock adjustment for every difference." };
            string no = "(auto)", dt = DateTime.Today.ToString("yyyy-MM-dd"), wh = "", rem = "", status = "Draft";
            if (id > 0)
            {
                var h = Query(@"SELECT v.*, a.AdjNo FROM INV_PhysicalVerification v LEFT JOIN INV_StockAdjustment a ON a.AdjID=v.AdjID WHERE v.PVID=@id", P("@id", id));
                if (h.Rows.Count == 0) return HttpNotFound();
                var r = h.Rows[0];
                no = S(r, "PVNo"); dt = DS(r["PVDate"]); wh = S(r, "WarehouseID"); rem = S(r, "Remarks"); status = S(r, "Status");
                if (status == "Posted") page.ApprovalInfo = "Posted on " + DateFormat.ToDisplayAuto(r["PostedDate"]) + (string.IsNullOrEmpty(S(r, "AdjNo")) ? " - no differences, no adjustment needed." : " - adjustment " + S(r, "AdjNo"));
                foreach (DataRow m in Query(@"SELECT d.ItemID, i.ItemCode + ' - ' + i.ItemName AS ItemName, ISNULL(u.UnitName,'') AS UnitName, d.PhysicalQty, d.SystemQty, d.Remarks,
                                                     dbo.FN_INV_Stock(d.ItemID, @wh) AS LiveQty
                                              FROM INV_PhysicalVerificationDetail d JOIN Item_Setup i ON i.ID=d.ItemID LEFT JOIN Item_Unit u ON u.Id=d.UnitID WHERE d.PVID=@id ORDER BY d.ID",
                                              P("@id", id), P("@wh", int.Parse(wh))).Rows)
                    page.Lines.Add(new LineVm { ItemID = Convert.ToInt32(m["ItemID"]), ItemName = S(m, "ItemName"), UnitName = S(m, "UnitName"), Qty = Convert.ToDecimal(m["PhysicalQty"]),
                        Info1 = status == "Posted" ? Dec(m, "SystemQty") : Dec(m, "LiveQty"), Remarks = S(m, "Remarks") });
            }
            page.DocNo = no; page.Status = status;
            page.ReadOnly = status == "Posted";
            page.CanPost = id > 0 && status == "Draft";
            page.Fields.Add(new DocField { Name = "DocNo", Label = "Verification No", Type = "readonly", Value = no, Col = 2 });
            page.Fields.Add(new DocField { Name = "Date", Label = "Date", Type = "date", Value = dt, Required = true, Col = 2 });
            page.Fields.Add(new DocField { Name = "WarehouseID", Label = "Warehouse", Type = "select", Value = wh, Options = Warehouses(false), Required = true, Col = 3 });
            page.Fields.Add(new DocField { Name = "Remarks", Label = "Remarks", Type = "text", Value = rem, Col = 5 });
            return View("Doc", page);
        }

        [HttpPost, ValidateAntiForgeryToken]
        public JsonResult SavePV(string model)
        {
            try
            {
                var d = Parse(model);
                var ps = new List<SqlParameter> {
                    P("@PVID", d.Id), P("@PVDate", d.Date), P("@WarehouseID", d.WarehouseID), P("@Remarks", d.Remarks),
                    P("@UserID", UserID), P("@CompanyID", CompanyID) };
                long id = ExecSave("USP_INV_PV_Save", ps, d.Lines);
                return JOk("Verification saved (draft).", id, Url.Action("PV", new { id = id }));
            }
            catch (Exception ex) { return JFail(ex); }
        }

        [HttpPost, ValidateAntiForgeryToken]
        public JsonResult PostPV(long id)
        {
            try
            {
                using (var con = new SqlConnection(connectionString))
                using (var cmd = new SqlCommand("USP_INV_PV_Post", con) { CommandType = CommandType.StoredProcedure, CommandTimeout = 90 })
                {
                    cmd.Parameters.AddWithValue("@PVID", id);
                    cmd.Parameters.AddWithValue("@UserID", UserID);
                    cmd.Parameters.AddWithValue("@CompanyID", (object)CompanyID);
                    var o = cmd.Parameters.Add("@AdjID", SqlDbType.BigInt);
                    o.Direction = ParameterDirection.Output;
                    con.Open();
                    cmd.ExecuteNonQuery();
                    return JOk(o.Value == DBNull.Value ? "Posted. No differences found." : "Posted. Stock adjustment created.", id, Url.Action("PV", new { id = id }));
                }
            }
            catch (Exception ex) { return JFail(ex); }
        }

        [HttpGet]
        public JsonResult WarehouseItems(int wh)
        {
            var dt = Query(@"SELECT i.ID AS ItemID, i.ItemCode + ' - ' + i.ItemName AS ItemName, ISNULL(u.UnitName,'') AS UnitName, SUM(t.TransactionQty) AS Bal
                             FROM StockTransaction t JOIN Item_Setup i ON i.ID=t.ItemID LEFT JOIN Item_Unit u ON u.Id=i.UnitID
                             WHERE t.WarehouseID=@wh AND ISNULL(t.Status,1)=1 GROUP BY i.ID, i.ItemCode, i.ItemName, u.UnitName ORDER BY i.ItemName", P("@wh", wh));
            return Json(new { ok = true, lines = dt.Rows.Cast<DataRow>().Select(r => new { ItemID = r["ItemID"], ItemName = S(r, "ItemName"), UnitName = S(r, "UnitName"), Qty = r["Bal"], Info1 = r["Bal"] }) }, JsonRequestBehavior.AllowGet);
        }

        [HttpGet]
        public JsonResult ItemStock(int item, int wh)
        {
            var dt = Query("SELECT dbo.FN_INV_Stock(@i,@w) AS Bal, ISNULL(u.UnitName,'') AS UnitName FROM Item_Setup s LEFT JOIN Item_Unit u ON u.Id=s.UnitID WHERE s.ID=@i", P("@i", item), P("@w", wh));
            return Json(new { ok = dt.Rows.Count > 0, qty = dt.Rows.Count > 0 ? dt.Rows[0]["Bal"] : 0, unit = dt.Rows.Count > 0 ? S(dt.Rows[0], "UnitName") : "" }, JsonRequestBehavior.AllowGet);
        }

        // =====================================================================
        // 10. STOCK VALUATION
        // =====================================================================
        public ActionResult Valuation(string asOn, string warehouse, string category)
        {
            if (string.IsNullOrEmpty(asOn)) asOn = DateTime.Today.ToString("yyyy-MM-dd");
            var p = new ReportPage { Title = "Stock Valuation Report", Action = "Valuation", HiddenColumns = new List<string> { "ItemID" }, TotalColumns = new List<string> { "StockValue" },
                Subtitle = "Weighted-average cost of receipts (item master purchase rate is used when no priced receipt exists)." };
            p.Filters.Add(new FilterField { Name = "asOn", Label = "As on date", Type = "date", Value = asOn });
            p.Filters.Add(new FilterField { Name = "warehouse", Label = "Warehouse", Type = "select", Value = warehouse, Options = Warehouses(true) });
            p.Filters.Add(new FilterField { Name = "category", Label = "Category", Type = "select", Value = category, Options = Categories() });
            try { p.Data = Proc("USP_INV_StockValuation", P("@AsOnDate", D(asOn)), P("@WarehouseID", I(warehouse)), P("@CategoryID", I(category))); }
            catch (Exception ex) { p.Error = ErrorHelper.Friendly(ex, "load the report"); }
            return View("Report", p);
        }

        // =====================================================================
        // 11. LOW STOCK / REORDER ALERT
        // =====================================================================
        public ActionResult LowStock(string warehouse)
        {
            var p = new ReportPage { Title = "Low Stock / Reorder Alert", Action = "LowStock", HiddenColumns = new List<string> { "ItemID" }, StatusColumn = "AlertStatus" };
            p.Filters.Add(new FilterField { Name = "warehouse", Label = "Warehouse", Type = "select", Value = warehouse, Options = Warehouses(true) });
            try { p.Data = Proc("USP_INV_LowStock", P("@WarehouseID", I(warehouse))); }
            catch (Exception ex) { p.Error = ErrorHelper.Friendly(ex, "load the report"); }
            return View("Report", p);
        }
    }
}
