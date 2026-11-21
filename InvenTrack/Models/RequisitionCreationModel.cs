using System;
using System.Collections.Generic;
using System.Web.Mvc;

namespace InvenTrack.Models
{
    public class Requisition
    {
        public long ID { get; set; }

        public string ReqNo { get; set; }

        public DateTime ReqDate { get; set; }
            = DateTime.Now;

        public int WarehouseID { get; set; }

        public string Remarks { get; set; }

        public string Status { get; set; }
            = "Pending";

        public DateTime CreationDate { get; set; }
            = DateTime.Now;

        public List<RequisitionDetail> Details
        { get; set; }
            = new List<RequisitionDetail>();
    }

    public class RequisitionDetail
    {
        public long ID { get; set; }

        public long ReqID { get; set; }

        public int ItemID { get; set; }

        public int UnitID { get; set; }

        public decimal Quantity { get; set; }

        public string Remarks { get; set; }
    }

    public class RequisitionCreationModel
    {
        public Requisition RequisitionCreation
        { get; set; }
            = new Requisition();

        public List<RequisitionDetail>
            RequisitionCreationDetailsList
        { get; set; }
            = new List<RequisitionDetail>();

        public List<SelectListItem> Warehouses
        { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> Items
        { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> Units
        { get; set; }
            = new List<SelectListItem>();
    }
 
}