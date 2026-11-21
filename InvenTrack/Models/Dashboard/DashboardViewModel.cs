using System;
using System.Collections.Generic;

namespace InvenTrack.Models.Dashboard
{
    /// <summary>
    /// View model for the main dashboard. Filled from the
    /// USP_Dashboard_GetData stored procedure (9 result sets).
    /// Property names match the procedure's column names.
    /// </summary>
    public class DashboardViewModel
    {
        public DateTime FromDate { get; set; }
        public DateTime ToDate { get; set; }
        public string UserFullName { get; set; }
        public string ErrorMessage { get; set; }

        public DashboardKpi Kpi { get; set; } = new DashboardKpi();
        public List<DashboardMonth> Trend { get; set; } = new List<DashboardMonth>();
        public List<DashboardPOStatus> POStatus { get; set; } = new List<DashboardPOStatus>();
        public List<DashboardSupplier> TopSuppliers { get; set; } = new List<DashboardSupplier>();
        public List<DashboardPendingPO> PendingApprovals { get; set; } = new List<DashboardPendingPO>();
        public List<DashboardPendingRequisition> PendingRequisitions { get; set; } = new List<DashboardPendingRequisition>();
        public List<DashboardPendingGRN> PendingGRN { get; set; } = new List<DashboardPendingGRN>();
        public List<DashboardStock> Stock { get; set; } = new List<DashboardStock>();
        public List<DashboardRecentGRN> RecentGRN { get; set; } = new List<DashboardRecentGRN>();
    }

    public class DashboardKpi
    {
        public int TotalRequisition { get; set; }
        public int PendingRequisition { get; set; }
        public int PendingRequisitionLines { get; set; }
        public int TotalPO { get; set; }
        public decimal TotalPOValue { get; set; }
        public int PendingPOApproval { get; set; }
        public decimal PendingPOApprovalValue { get; set; }
        public int ApprovedPO { get; set; }
        public int RejectedPO { get; set; }
        public int PendingGRNPO { get; set; }
        public decimal PendingGRNQty { get; set; }
        public int TotalGRN { get; set; }
        public decimal TotalGRNValue { get; set; }
        public decimal TotalReceivedQty { get; set; }
        public int ActiveSupplier { get; set; }
        public int ActiveItem { get; set; }
        public int LowStockItem { get; set; }
        public int TotalBuyer { get; set; }
    }

    public class DashboardMonth
    {
        public DateTime MonthStart { get; set; }
        public string MonthLabel { get; set; }
        public int RequisitionCount { get; set; }
        public int POCount { get; set; }
        public decimal POValue { get; set; }
        public int GRNCount { get; set; }
        public decimal GRNValue { get; set; }
    }

    public class DashboardPOStatus
    {
        public string Status { get; set; }
        public int POCount { get; set; }
        public decimal POValue { get; set; }
    }

    public class DashboardSupplier
    {
        public long SupplierID { get; set; }
        public string SupplierName { get; set; }
        public int POCount { get; set; }
        public decimal POValue { get; set; }
        public decimal ReceivedValue { get; set; }
    }

    public class DashboardPendingPO
    {
        public long POID { get; set; }
        public string PONo { get; set; }
        public DateTime? PODate { get; set; }
        public string SupplierName { get; set; }
        public decimal POValue { get; set; }
        public string CreatedBy { get; set; }
        public int DaysPending { get; set; }
    }

    public class DashboardPendingRequisition
    {
        public long ReqID { get; set; }
        public string ReqNo { get; set; }
        public DateTime? ReqDate { get; set; }
        public string WarehouseName { get; set; }
        public int OpenLines { get; set; }
        public decimal ReqQty { get; set; }
        public decimal OrderedQty { get; set; }
        public decimal BalanceQty { get; set; }
        public int DaysPending { get; set; }
    }

    public class DashboardPendingGRN
    {
        public long POID { get; set; }
        public string PONo { get; set; }
        public DateTime? PODate { get; set; }
        public string SupplierName { get; set; }
        public decimal POQty { get; set; }
        public decimal ReceivedQty { get; set; }
        public decimal BalanceQty { get; set; }
        public decimal ReceivedPercent { get; set; }
    }

    public class DashboardStock
    {
        public int ItemID { get; set; }
        public string ItemName { get; set; }
        public string CategoryName { get; set; }
        public string UnitName { get; set; }
        public decimal OpeningStock { get; set; }
        public decimal MovementQty { get; set; }
        public decimal CurrentStock { get; set; }
        public decimal ReOrderLevel { get; set; }
        public decimal MinimumStock { get; set; }
        public string StockStatus { get; set; }
    }

    public class DashboardRecentGRN
    {
        public long GRNID { get; set; }
        public string GRNNo { get; set; }
        public DateTime? GRNDate { get; set; }
        public string PONo { get; set; }
        public string SupplierName { get; set; }
        public decimal ReceiveQty { get; set; }
        public decimal GRNValue { get; set; }
        public string Status { get; set; }
    }
}
