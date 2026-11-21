using System;
using System.ComponentModel.DataAnnotations;
using System.Linq;

namespace InvenTrack.Models.Settings
{
    /// <summary>
    /// Company branding used on every page, printout and export.
    /// Stored as a single row (Id = 1) in dbo.CompanySettings.
    /// </summary>
    public class CompanySettings
    {
        public const string DefaultLogo = "~/Content/images/logo-placeholder.svg";

        public int Id { get; set; } = 1;

        [Required, StringLength(200)]
        [Display(Name = "Company name")]
        public string CompanyName { get; set; }

        [Required, StringLength(20)]
        [Display(Name = "Short name")]
        public string ShortName { get; set; }

        [StringLength(500)]
        public string Address { get; set; }

        [StringLength(50)]
        public string Phone { get; set; }

        [StringLength(150), EmailAddress]
        public string Email { get; set; }

        [StringLength(200)]
        public string Website { get; set; }

        [StringLength(300)]
        [Display(Name = "Logo")]
        public string LogoPath { get; set; }

        [Required, StringLength(10)]
        public string Currency { get; set; }

        public DateTime? UpdatedAt { get; set; }

        /// <summary>Logo path to use, falling back to the placeholder.</summary>
        public string LogoOrDefault
        {
            get { return string.IsNullOrWhiteSpace(LogoPath) ? DefaultLogo : LogoPath; }
        }

        /// <summary>Up to two letters for compact badges (e.g. "DM").</summary>
        public string Initials
        {
            get
            {
                string source = string.IsNullOrWhiteSpace(ShortName) ? CompanyName : ShortName;
                if (string.IsNullOrWhiteSpace(source)) return "IT";
                var letters = source.Where(char.IsLetterOrDigit).Take(2).ToArray();
                return new string(letters).ToUpperInvariant();
            }
        }

        /// <summary>Address, phone and e-mail on one line for document headers.</summary>
        public string ContactLine
        {
            get
            {
                return string.Join("  |  ", new[]
                {
                    Address,
                    string.IsNullOrWhiteSpace(Phone) ? null : "Phone: " + Phone,
                    string.IsNullOrWhiteSpace(Email) ? null : "Email: " + Email,
                    Website
                }.Where(s => !string.IsNullOrWhiteSpace(s)));
            }
        }

        public static CompanySettings Defaults()
        {
            return new CompanySettings
            {
                CompanyName = "Demo Manufacturing Ltd.",
                ShortName = "DML",
                Address = "Dhaka, Bangladesh",
                Currency = "BDT",
                LogoPath = DefaultLogo
            };
        }
    }
}
