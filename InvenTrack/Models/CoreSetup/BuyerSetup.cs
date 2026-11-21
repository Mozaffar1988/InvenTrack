using System;
using System.Collections.Generic;

namespace InvenTrack.Models.CoreSetup
{
    public class BuyerSetup
    {
        public int ID { get; set; }

        public string Description { get; set; }

        public string ContactPerson { get; set; }

        public string Country { get; set; }

        public string Address { get; set; }

        public string TelNo { get; set; }

        public string Telno2 { get; set; }

        public string Fax { get; set; }

        public string InspectingAgent { get; set; }

        public string Email { get; set; }

        public string Prefix { get; set; }

        public byte Status { get; set; }

        public int? LabDipApproval { get; set; }

        public int? CompanyAssoc { get; set; }

        public int? HeadUser { get; set; }

        public DateTime? CreationDate { get; set; }
            = DateTime.Now;

        public int? OrderUnlock { get; set; }

        public int? IsShow { get; set; }
    }

    public class BuyerSetupModel
    {
        public BuyerSetup BuyerSetup { get; set; }
            = new BuyerSetup();
    }
}