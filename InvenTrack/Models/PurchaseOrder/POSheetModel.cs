using System;
using System.Collections.Generic;

namespace InvenTrack.Models.PurchaseOrder
{
    public class POSheetModel
    {
        public long POID { get; set; }

        public string PONO { get; set; }

        public DateTime PODate { get; set; }

        // Company Information

        public string CompanyName { get; set; }

        public string CompanyAddress { get; set; }

        // Supplier Information

        public string SupplierName { get; set; }

        public string SupplierAddress { get; set; }

        // PO Information

        public string Currency { get; set; }

        public string PaymentTerm { get; set; }

        public string PaymentMode { get; set; }

        public string POType { get; set; }

        public string Remarks { get; set; }

        // User Information

        public string CreatedBy { get; set; }

        public string ApprovalName { get; set; }

        // Total

        public decimal GrandTotal { get; set; }

        // Details

        public List<POSheetDetail> Details
        { get; set; }
            = new List<POSheetDetail>();
    }


    public class POSheetDetail
    {
        public long PODetailID { get; set; }

        public string ItemName { get; set; }

        public string Unit { get; set; }

        public decimal POQty { get; set; }

        public decimal Rate { get; set; }

        public decimal Amount { get; set; }
    }
}