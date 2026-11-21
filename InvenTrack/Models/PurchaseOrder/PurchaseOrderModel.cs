using System;
using System.Collections.Generic;
using System.Web.Mvc;

namespace InvenTrack.Models.PurchaseOrder
{
    public class POMaster
    {
        public long POID { get; set; }

        public string PONo { get; set; }

        public DateTime PODate { get; set; }
            = DateTime.Now;

        public long SupplierID { get; set; }

        public int WarehouseID { get; set; }

        public long CurrencyID { get; set; }

        public decimal CurrencyRate { get; set; }

        public int PaymentTermID { get; set; }

        public int PaymentModeID { get; set; }

        public int POTypeID { get; set; }

        public string Remarks { get; set; }

        public decimal TotalAmount { get; set; }

        public string Status { get; set; }
            = "Pending";

        public int POCreatedBy { get; set; }

        public long ReqID { get; set; }
    }

    public class PurchaseOrderDetail
    {
        public long ReqID { get; set; }
        public long PODetailID { get; set; }
        public DateTime ReqDate { get; set; }
        public decimal OrderedQty { get; set; }

        public long POID { get; set; }

        public long ReqDetailID { get; set; }

        public int ItemID { get; set; }

        public string ItemName { get; set; }
        public string ReqNo { get; set; }
        public string WarehouseName { get; set; }

        public int UnitID { get; set; }

        public string UnitName { get; set; }

        public decimal ReqQty { get; set; }

        public decimal POQty { get; set; }

        public decimal BalanceQty { get; set; }

        public decimal Rate { get; set; }

        public decimal Amount { get; set; }

    }

    public class POCreateModel
    {
        public DateTime FromDate { get; set; }
        public DateTime ToDate { get; set; }
        public POMaster POMaster
        { get; set; }
            = new POMaster();

        public List<PurchaseOrderDetail> PODetails
        { get; set; }
            = new List<PurchaseOrderDetail>();

        public List<SelectListItem> Suppliers
        { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> Currencies
        { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> PaymentTerms
        { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> PaymentModes
        { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> POTypes
        { get; set; }
            = new List<SelectListItem>();
    }
}