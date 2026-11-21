using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace InvenTrack.Models
{
    public class GeneralStoreViewModels
    {
    }

    public class GeneralStorePendingGRNDashboard
    {
        public int Id { get; set; }
        public int BuyerId { get; set; }
        public string Buyer { get; set; }
        public string OrderNo { get; set; }
        public DateTime RequitionDate { get; set; } = DateTime.Now;
        public DateTime CreationDate { get; set; } = DateTime.Now; // Default to current date and time
        public string Remarks { get; set; }
    }

    public class GeneralStorePendingGRNDashboardDetails
    {
        public int RQDId { get; set; }
        public int ReqId { get; set; }
        public int ItemId { get; set; }  // Add this property
        public string ItemName { get; set; }  // Add this property
        public int UnitId { get; set; }
        public string UnitName { get; set; }
        public double Quantity { get; set; }
        public int BuyerId { get; set; }
        public string Buyer { get; set; }
        public string OrderNo { get; set; }
        public DateTime CreationDate { get; set; } = DateTime.Now;
        public double POQty { get; set; } // New field for PO Qty
        public decimal Rate { get; set; } // New field for Rate
        public bool Action { get; set; } // New field for Action checkbox
    }

    public class Supplier
    {
        public int Id { get; set; }
        public string Name { get; set; }
    }

    public class GenaralStoreDashboard
    {
        public List<GeneralStorePendingGRNDashboard> pendingGRNList { get; set; }
        public List<GeneralStorePendingGRNDashboardDetails> pendingGRNListDetails { get; set; }
        public int TotalNoOfGRN { get; set; }
       
    }
}