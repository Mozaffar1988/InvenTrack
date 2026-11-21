using System;
using System.Collections.Generic;

namespace InvenTrack.Models.GRN
{
    public class GRNCreateModel
    {
        public long POID { get; set; }

        public string PONo { get; set; }

        public DateTime PODate { get; set; }

        public long SupplierID { get; set; }

        public string SupplierName { get; set; }

        public int WarehouseID { get; set; }

        public string WarehouseName { get; set; }

        public string GRNNo { get; set; }

        public DateTime GRNDate { get; set; }

        public string VehicleNo { get; set; }

        public string ChallanNo { get; set; }

        public string InvoiceNo { get; set; }

        public string Remarks { get; set; }
        public string SupplierPrefix{get;set;}

        public GRNCreateModel()
        {
            Details =
                new List<GRNCreateDetailModel>();
        }

        public List<GRNCreateDetailModel>
            Details
        {
            get;
            set;
        }
    }

    public class GRNCreateDetailModel
    {
        public long PODetailID { get; set; }

        public int ItemID { get; set; }

        public string ItemName { get; set; }

        public int UnitID { get; set; }

        public string UnitName { get; set; }

        public decimal POQty { get; set; }

        public decimal PreviousReceivedQty { get; set; }

        public decimal BalanceQty { get; set; }

        public decimal ReceiveQty { get; set; }

        public decimal Rate { get; set; }

        public decimal Amount { get; set; }

        public string LotNo { get; set; }

        public string BatchNo { get; set; }
    }
}