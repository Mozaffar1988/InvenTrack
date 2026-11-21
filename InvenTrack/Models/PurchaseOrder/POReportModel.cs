using System;
using System.Collections.Generic;
using System.Web.Mvc;

namespace InvenTrack.Models.PurchaseOrder
{
    public class POReportModel
    {
        public DateTime FromDate { get; set; }
            = DateTime.Today.AddMonths(-1);

        public DateTime ToDate { get; set; }
            = DateTime.Today;

        public int CompanyID { get; set; }

        public long SupplierID { get; set; }

        public string PONo { get; set; }

        public string Status { get; set; }

        public List<SelectListItem> Companies
        { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> Suppliers
        { get; set; }
            = new List<SelectListItem>();

        public List<POReportRow> Data
        { get; set; }
            = new List<POReportRow>();

        public decimal TotalAmount
        {
            get;
            set;
        }
    }

    public class POReportRow
    {
        public long POID { get; set; }

        public string PONo { get; set; }

        public DateTime PODate { get; set; }

        public string CompanyName { get; set; }

        public string SupplierName { get; set; }

        public decimal TotalAmount { get; set; }

        public string Status { get; set; }

        public string CreatedBy { get; set; }

        public string ApprovedBy { get; set; }
    }


}