using System;
using System.Collections.Generic;
using System.Web.Mvc;

namespace InvenTrack.Models.CoreSetup
{
    public class PurchaseOrderModel
    {
        public long SupplierID { get; set; }

        public string SupplierCode { get; set; }

        public string SupplierName { get; set; }

        public string ContactPerson { get; set; }

        public string MobileNo { get; set; }

        public string EmailAddress { get; set; }

        public string Address { get; set; }

        public long? CompanyID { get; set; }

        public long? APHeadID { get; set; }

        public decimal CreditLimit { get; set; }

        public decimal OpeningBalance { get; set; }

        public bool IsActive { get; set; } = true;

        public DateTime CreationDate { get; set; } = DateTime.Now;

        public int? CreatedBy { get; set; }
    }

    public class SupplierSetupModel
    {
        public PurchaseOrderModel SupplierSetup { get; set; }
            = new PurchaseOrderModel();

        public List<SelectListItem> Companies { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> APHeads { get; set; }
            = new List<SelectListItem>();
    }
}