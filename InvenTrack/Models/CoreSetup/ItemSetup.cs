using System;
using System.Collections.Generic;
using System.Web.Mvc;

namespace InvenTrack.Models.CoreSetup
{
    public class ItemSetup
    {
        public int ID { get; set; }

        public string ItemCode { get; set; }

        public string ItemName { get; set; }

        public int CategoryID { get; set; }

        public int UnitID { get; set; }

        public decimal OpeningStock { get; set; }

        /// <summary>Warehouse that receives the opening stock (posted to the stock ledger).</summary>
        public int OpeningWarehouseID { get; set; }

        public decimal ReOrderLevel { get; set; }

        public string StockType { get; set; }

        public string Remarks { get; set; }

        public bool Status { get; set; } = true;

        public DateTime CreationDate { get; set; }
            = DateTime.Now;
    }

    public class ItemSetupModel
    {
        public ItemSetup ItemSetup { get; set; }
            = new ItemSetup();

        public List<SelectListItem> Categories { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> Units { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> Warehouses { get; set; }
            = new List<SelectListItem>();
    }
}