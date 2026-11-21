using System;
using System.Collections.Generic;
using System.Web.Mvc;

namespace InvenTrack.Models.CoreSetup
{
    public class UserSetup
    {
        public short ID { get; set; }

        public string UserName { get; set; }

        public string Password { get; set; }

        public byte DomainID { get; set; }

        public byte Status { get; set; }

        public int? SubDomainID { get; set; }

        public long? CompanyID { get; set; }
        public string FullName { get; set; }
        public bool Login { get; set; }

        public short? UserLanguageID { get; set; }

        public bool LoggingStatus { get; set; }

        public bool IsBlocked { get; set; }

        public int? BusinessID { get; set; }

        public string CurrentIP { get; set; }

        public string EmailAddress { get; set; }

        public string UserCode { get; set; }

        public bool GatePass_Approval { get; set; }

        public bool GatePass_CheckOut { get; set; }

        public bool GatePass_MarkOut { get; set; }

        public int? GatePass_CompanyID { get; set; }

        public DateTime? TransactionDate { get; set; }

        public DateTime? LastLoginTime { get; set; }

        public DateTime? CreationDate { get; set; }

        public int? EmpID { get; set; }

        public int? FailedLoginCount { get; set; }

        public DateTime? LastFailedLoginDate { get; set; }

       // public bool IsBlocked { get; set; }

        public DateTime? SessionEndTime { get; set; }
    }

    public class UserSetupModel
    {
        public UserSetup UserSetup { get; set; } = new UserSetup();

        public List<SelectListItem> Companies { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> Businesses { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> Domains { get; set; }
            = new List<SelectListItem>();

        public List<SelectListItem> Languages { get; set; }
            = new List<SelectListItem>();
    }
}