using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace InvenTrack.Models.PurchaseOrder
{
    public class POPendingApproval
    {
        public bool IsSelected { get; set; }

        public long POID { get; set; }

        public string PONo { get; set; }

        public DateTime PODate { get; set; }

        public string SupplierName { get; set; }

        public decimal TotalAmount { get; set; }

        public string CreatedBy { get; set; }

        public DateTime CreationDate { get; set; }

        public string ApprovalRemarks { get; set; }
    }
    public class POApprovalItem
    {
        public long POID { get; set; }

        public string Remarks { get; set; }
    }

    public class POApprovalRequest
    {
        public string Status { get; set; }

        public List<POApprovalItem> Items
        { get; set; }
    }
}