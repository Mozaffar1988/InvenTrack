using System;
using System.Collections.Generic;

namespace InvenTrack.Models
{
    public class RequisitionSheetModel
    {
        public long ReqID { get; set; }

        public string ReqNo { get; set; }

        public DateTime ReqDate { get; set; }

        public string CompanyName { get; set; }

        public string CompanyAddress { get; set; }

        public string WarehouseName { get; set; }

        public string CreatedBy { get; set; }

        public DateTime CreationDate { get; set; }

        public string Remarks { get; set; }

        public List<RequisitionSheetDetail> Details
            = new List<RequisitionSheetDetail>();
    }

    public class RequisitionSheetDetail
    {
        public long ReqDetailID { get; set; }

        public string ItemName { get; set; }

        public string Unit { get; set; }

        public decimal Quantity { get; set; }

        public string Remarks { get; set; }
    }
}