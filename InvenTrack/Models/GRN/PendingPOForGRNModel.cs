using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;

namespace InvenTrack.Models.GRN
{
    public class PendingPOForGRNModel
    {
        public long POID { get; set; }

        public string PONo { get; set; }

        public DateTime PODate { get; set; }

        public string SupplierName { get; set; }

        public decimal TotalPOQty { get; set; }

        public decimal ReceivedQty { get; set; }

        public decimal BalanceQty { get; set; }

        public string Status { get; set; }
    }
}