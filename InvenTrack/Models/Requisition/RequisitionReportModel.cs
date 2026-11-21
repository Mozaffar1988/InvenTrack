using System;
using System.Collections.Generic;
using System.Linq;
using System.Web;
using System.Web.Mvc;

namespace InvenTrack.Models.ReportModels
{
    public class RequisitionReportModel
    {
        public DateTime FromDate { get; set; }
        public DateTime ToDate { get; set; }

        public int CompanyID { get; set; }

        public int WarehouseID { get; set; }

        public string ReqNo { get; set; }

        public string Status { get; set; }

        public List<SelectListItem> Companies
        { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> Warehouses
        { get; set; }
            = new List<SelectListItem>();

        public List<RequisitionReportRow> Data
        { get; set; }
            = new List<RequisitionReportRow>();
    }

    public class RequisitionReportRow
    {
        public long ReqID { get; set; }

        public string ReqNo { get; set; }

        public DateTime ReqDate { get; set; }

        public string CompanyName { get; set; }

        public string WarehouseName { get; set; }

        public string Status { get; set; }

        public string CreatedBy { get; set; }

        public DateTime CreationDate { get; set; }
    }
}