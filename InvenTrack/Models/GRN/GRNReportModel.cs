using System;
using System.Collections.Generic;

namespace InvenTrack.Models.GRN
{
    public class GRNReportModel
    {
        public long GRNID { get; set; }

        public string GRNNo { get; set; }

        public DateTime GRNDate { get; set; }

        public string PONo { get; set; }

        public string SupplierName { get; set; }

        public string VehicleNo { get; set; }

        public string ChallanNo { get; set; }

        public string InvoiceNo { get; set; }

        public string Remarks { get; set; }

        public decimal TotalQty { get; set; }

        public decimal TotalAmount { get; set; }

        public List<GRNReportDetailModel>
            Details
        { get; set; }
    }

    public class GRNReportDetailModel
    {
        public string ItemName { get; set; }

        public string UnitName { get; set; }

        public decimal ReceiveQty { get; set; }

        public decimal Rate { get; set; }

        public decimal Amount { get; set; }

        public string LotNo { get; set; }

        public string BatchNo { get; set; }
    }
}