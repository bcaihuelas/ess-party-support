################################################################################
#  ess-party-support
#  Party families for vote recall in the European Social Survey,
#  rounds 1-11 (2002-2023)
#
#  Berta Caihuelas Navajas (bcaihuel@clio.uc3m.es)
#  Developed for: Caihuelas Navajas, Tirado Castro & Mayoral, "Legitimacy Under
#  Pressure: Dynamics of Trust in the European Union Amid Polycrisis",
#  European Union Politics.
#
#  1_ESS_harmonisation.R
#
#  Builds a respondent-level dataset from the ESS cumulative file with:
#    - vote recall linked to the reference national election and to party
#      families (Partyfacts -> Manifesto Project, with a CHES fallback)
#    - household income harmonised across the 2008 change in the ESS question
#    - Oesch social class (16 / 8 / 5 classes) from ISCO-88 and ISCO-08
#  Any other ESS variable can be carried through by listing it in EXTRA_VARS
#  (section 0).
#
#    in : 2_ESS_election_dates.csv        (included)
#         3_ESS_partyfacts_crosswalk.csv  (included)
#         4_CHES_party_families.csv       (included)
#         public_data/                    (ESS, Partyfacts, Manifesto Project;
#                                          download, see README.md)
#    out: 5_ESS_harmonised.csv
#         output/1_harmonisation_log.txt  (checks and sample counts)
#
#  STRUCTURE
#    0. Setup
#    1. Raw ESS: variable selection and party vote
#    2. Socio-demographics (gender, age, education, Oesch social class)
#    3. Household income, harmonised across rounds
#    4. Survey year, interview date and reference election
#    5. Party families (ESS -> Partyfacts -> Manifesto Project / CHES)
#    6. Country selection and final dataset
#
#  The code for the vote-recall harmonisation builds on Sophie E. Hill's
#  ess-cumulative / ess-partyfacts-crosswalk (https://github.com/sophieehill).
#  The Oesch class schema follows Daniel Oesch's ESS syntax
#  (https://people.unil.ch/danieloesch/scripts/).
#
#  Run time: about 1-5 minutes, most of it reading the two .sav files.
#  Checked with R 4.3.3; packages: dplyr, tidyr, data.table, haven.
################################################################################


################################################################################
### 0. SETUP
################################################################################

rm(list = ls())

# Set this to the folder containing this script.
PROJECT_DIR <- "."

# Countries to keep in the output (ESS two-letter codes). The default is the
# 24-country sample of the article: EU member states plus the UK, without
# Croatia, Luxembourg and Romania. Set to NULL to keep every ESS country; note
# that party families are only linked for the countries covered by
# 3_ESS_partyfacts_crosswalk.csv.
KEEP_COUNTRIES <- c("AT", "BE", "BG", "CY", "CZ", "DE", "DK", "EE", "GR", "ES",
                    "FI", "FR", "HU", "IE", "IT", "LT", "LV", "MT", "NL", "PL",
                    "PT", "SE", "SI", "SK", "GB")

# Other ESS variables to keep in the output, unchanged (ESS names). They must
# be in public_data/ESS_allrounds.sav. Example:
#   EXTRA_VARS <- c("trstep", "trstprl", "stfdem", "imwbcnt")
EXTRA_VARS <- c()

pkgs <- c("dplyr", "tidyr", "data.table", "haven")
new  <- pkgs[!pkgs %in% rownames(installed.packages())]
if (length(new)) install.packages(new)
suppressMessages({
  library(dplyr); library(tidyr); library(data.table); library(haven)
})

pub_dir <- file.path(PROJECT_DIR, "public_data")
out_dir <- file.path(PROJECT_DIR, "output")
dir.create(out_dir, showWarnings = FALSE)

f_in <- function(x, public = FALSE) {
  f <- file.path(if (public) pub_dir else PROJECT_DIR, x)
  if (!file.exists(f)) stop("Missing input file: ", f, "  (see README.md)")
  f
}

log_file <- file.path(out_dir, "1_harmonisation_log.txt")
sink(log_file, split = TRUE)
options(width = 160)
cat("Harmonisation run:", format(Sys.time(), "%Y-%m-%d %H:%M"), "\n\n")


################################################################################
### 1. RAW ESS: VARIABLE SELECTION AND PARTY VOTE
###
### ESS cumulative file, rounds 1-11. The party-vote question is asked with a
### separate variable for every country-round (prtvtat, prtvtbbe, ...). We
### collapse them into one code per respondent. In Germany respondents report
### two votes; the variables ending in "de1" are dropped and the list vote
### ("de2") is kept, which is the one comparable with the PR vote elsewhere.
### Lithuania is handled in section 5.
################################################################################

ess_raw <- read_sav(f_in("ESS_allrounds.sav", public = TRUE))

ess <- ess_raw %>%
  select(essround, idno, cntry,
         starts_with("inw"),                         # interview dates
         gndr, agea, eduyrs, emplno, emplrel, uempla, uempli, domicil,
         starts_with("edulvl"), starts_with("isco"),
         starts_with("prtv"), -ends_with("de1"),     # party vote
         lrscale, vote, hinctnt, hinctnta,
         any_of(c("pspwght", "dweight")),            # weights (income, sec. 3)
         any_of(EXTRA_VARS))                         # user-chosen variables

missing_extra <- setdiff(EXTRA_VARS, names(ess))
if (length(missing_extra)) warning("Not in the ESS file, skipped: ", paste(missing_extra, collapse = ", "))

prtv_vars <- grep("^prtv", names(ess), value = TRUE)
ess$party.vote.num <- do.call(coalesce, lapply(ess[prtv_vars], function(v) as.numeric(zap_labels(v))))

# Keep the Lithuanian list-vote items for section 5, then drop the vote items.
lt_list_vars <- grep("^prtv[a-z]*lt1$", prtv_vars, value = TRUE)
ess$lt_list  <- do.call(coalesce, lapply(ess[lt_list_vars], function(v) as.numeric(zap_labels(v))))

ess <- ess %>%
  select(-all_of(prtv_vars)) %>%
  mutate(across(everything(), ~ if (inherits(., "haven_labelled")) zap_labels(.) else .),
         cntry = as.character(cntry), essround = as.numeric(essround), idno = as.numeric(idno))
rm(ess_raw); invisible(gc())

stopifnot(!anyDuplicated(ess[, c("essround", "cntry", "idno")]))
cat("Section 1 - raw ESS respondents:", nrow(ess), "\n")


################################################################################
### 2. SOCIO-DEMOGRAPHICS
################################################################################

# Gender: 1 = female, 0 = male
ess$female <- ifelse(ess$gndr == 1, 0, ifelse(ess$gndr == 2, 1, NA))

# Age
ess$age <- ifelse(ess$agea == 999, NA, ess$agea)
ess$age.group <- cut(ess$age, breaks = c(0, 20, 35, 50, 65, 75, 120))

# Education. Years of education (eduyrs) is used in the models; the ES-ISCED
# level is harmonised here for descriptive use only.
ess <- ess %>%
  mutate(edulvl = case_when(
    edulvlb %in% c(0)                                    ~ 1,  # < lower secondary
    edulvlb %in% c(113, 129, 212, 213, 221, 222, 223)    ~ 2,  # lower secondary
    edulvlb %in% c(229, 311, 312, 313, 321, 322, 323)    ~ 3,  # upper secondary
    edulvlb %in% c(412, 413, 421, 422, 423)              ~ 4,  # post-secondary non-tertiary
    edulvlb %in% c(510, 520, 610, 620, 710, 720, 800)    ~ 5,  # tertiary
    TRUE ~ NA_real_))

# --- Oesch social class ------------------------------------------------------
# Oesch's 16-class schema, collapsed to 8 and 5 classes. The models use the
# 5-class version (class5_r: 1 higher-grade service ... 5 unskilled workers).
# Occupation is ISCO-88 (iscoco) in rounds 1-5 and ISCO-08 (isco08) in 6-11.
# As in Oesch's syntax, the schema is not built for France (rounds 1-2) and
# Hungary (round 2), where employment relation (emplrel) was not asked.
#
# The rules below are Oesch's, written as ranges of 4-digit ISCO codes. They
# are applied in order, so a later rule overrides an earlier one, exactly as
# in the original line-by-line syntax.
#   who: "E" employees, "S" self-employed with <10 employees (with or without),
#        "S0" self-employed without employees, "S1" with 1-9 employees.
oesch_rules <- list(
  isco88 = tribble(
    ~cls, ~who, ~codes,
    2,  "S",  "2000-2229, 2300-2470",
    3,  "S1", "1000-1999, 3000-9333, 2230",
    4,  "S0", "1000-1999, 3000-9333, 2230",
    5,  "E",  "2100-2213",
    6,  "E",  "3100-3152, 3210-3213, 3434",
    7,  "E",  "6000-7442, 8310-8312, 8324-8330, 8332-8340",
    8,  "E",  "8000-8300, 8320-8321, 8331, 9153-9333",
    9,  "E",  "1000-1239, 2400-2429, 2441, 2470",
    10, "E",  "1300-1319, 3400-3433, 3440-3450",
    11, "E",  "4000-4112, 4114-4210, 4212-4222",
    12, "E",  "4113, 4211, 4223",
    13, "E",  "2220-2229, 2300-2320, 2340-2359, 2430-2440, 2442-2443, 2445, 2451, 2460",
    14, "E",  "2230, 2330-2332, 2444, 2446-2450, 2452-2455, 3200, 3220-3224, 3226, 3229-3340, 3460-3472, 3480",
    15, "E",  "3225, 3227-3228, 3473-3475, 5000-5113, 5122, 5131-5132, 5140-5141, 5143, 5160-5220, 8323",
    16, "E",  "5120-5121, 5123-5130, 5133-5139, 5142, 5149, 5230, 8322, 9100-9152"),
  isco08 = tribble(
    ~cls, ~who, ~codes,
    2,  "S",  "2000-2162, 2164-2165, 2200-2212, 2250, 2261-2262, 2300-2330, 2350-2352, 2359-2432, 2500-2619, 2621, 2630-2634, 2636-2640, 2642-2643",
    3,  "S1", "1000-1439, 2163, 2166, 2220-2240, 2260, 2263-2269, 2340-2342, 2353-2356, 2433-2434, 2620, 2622, 2635, 2641, 2650-2659, 3000-9629",
    4,  "S0", "1000-1439, 2163, 2166, 2220-2240, 2260, 2263-2269, 2340-2342, 2353-2356, 2433-2434, 2620, 2622, 2635, 2641, 2650-2659, 3000-9629",
    5,  "E",  "2100-2162, 2164-2165, 2500-2529",
    6,  "E",  "3100-3155, 3210-3214, 3252, 3500-3522",
    7,  "E",  "6000-7549, 8310-8312, 8330, 8332-8340, 8342-8344",
    8,  "E",  "8000-8300, 8320-8321, 8341, 8350, 9200-9334, 9600-9620, 9622-9629",
    9,  "E",  "1000-1300, 1320-1349, 2400-2432, 2610-2619, 2631, 100-110",
    10, "E",  "1310-1312, 1400-1439, 2433-2434, 3300-3339, 3343, 3350-3359, 3411, 5221, 200-210",
    11, "E",  "3340-3342, 3344, 4000-4131, 4200-4221, 4224-4413, 4415-4419",
    12, "E",  "4132, 4222, 4223, 5230, 9621",
    13, "E",  "2200-2212, 2250, 2261-2262, 2300-2330, 2350-2352, 2359, 2600, 2621, 2630, 2632-2634, 2636-2640, 2642-2643",
    14, "E",  "2163, 2166, 2220-2240, 2260, 2263-2269, 2340-2342, 2353-2356, 2620, 2622, 2635, 2641, 2650-2659, 3200, 3220-3230, 3250, 3253-3257, 3259, 3400-3410, 3412-3413, 3430-3433, 3435, 4414",
    15, "E",  "3240, 3251, 3258, 3420-3423, 3434, 5000-5120, 5140-5142, 5163, 5165, 5200, 5220, 5222-5223, 5241-5242, 5300-5321, 5400-5413, 5419, 8331",
    16, "E",  "5130-5132, 5150-5162, 5164, 5169, 5210-5212, 5240, 5243-5249, 5322-5329, 5414, 8322, 9100-9129, 9400-9520"))

in_codes <- function(x, codes) {
  hit <- rep(FALSE, length(x))
  for (r in trimws(strsplit(codes, ",")[[1]])) {
    b <- as.numeric(strsplit(r, "-")[[1]])
    hit <- hit | (x >= b[1] & x <= b[length(b)])
  }
  hit
}

oesch_class <- function(isco, emplrel, emplno, no_emplrel, scheme) {
  isco    <- ifelse(is.na(isco), -9, isco)
  emplrel <- ifelse(is.na(emplrel), 9, emplrel)          # missing -> treated as employee
  emplrel[no_emplrel] <- -9                              # not asked: class not built
  emplno  <- ifelse(is.na(emplno), 0, ifelse(emplno >= 10 & emplno <= 66665, 2,
                                     ifelse(emplno >= 1 & emplno <= 9, 1, emplno)))
  # 1 employee, 2 self-employed without employees, 3 with 1-9, 4 with 10+
  selfem <- case_when(emplrel %in% c(1, 9) ~ 1,
                      emplrel == 2 & emplno == 0 ~ 2,
                      emplrel == 3 ~ 2,
                      emplrel == 2 & emplno == 1 ~ 3,
                      emplrel == 2 & emplno == 2 ~ 4)
  rules <- oesch_rules[[scheme]]
  cls <- ifelse(selfem %in% 4, 1, -9)                    # large employers
  for (k in seq_len(nrow(rules))) {
    who <- switch(rules$who[k], E = selfem %in% 1, S = selfem %in% c(2, 3),
                  S0 = selfem %in% 2, S1 = selfem %in% 3)
    cls[who & in_codes(isco, rules$codes[k])] <- rules$cls[k]
  }
  ifelse(cls == -9, NA, cls)
}

early <- ess$essround <= 5
no_emplrel <- (ess$cntry == "FR" & ess$essround %in% 1:2) | (ess$cntry == "HU" & ess$essround == 2)
ess$class16_r <- NA_real_
ess$class16_r[early]  <- oesch_class(ess$iscoco[early], ess$emplrel[early], ess$emplno[early],
                                     no_emplrel[early], "isco88")
ess$class16_r[!early] <- oesch_class(ess$isco08[!early], ess$emplrel[!early], ess$emplno[!early],
                                     no_emplrel[!early], "isco08")

ess$class8_r <- c(1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8)[ess$class16_r]
ess$class5_r <- c(1, 1, 3, 3, 1, 2, 4, 5, 1, 2, 4, 5, 1, 2, 4, 5)[ess$class16_r]
#   class5_r: 1 higher-grade service, 2 lower-grade service, 3 small business
#             owners, 4 skilled workers, 5 unskilled workers

cat("Section 2 - class5_r:\n"); print(table(ess$essround, ess$class5_r, useNA = "ifany"))


################################################################################
### 3. HOUSEHOLD INCOME, HARMONISED ACROSS ROUNDS
###
### The ESS changed the income question in round 4 (2008):
###   rounds 1-3: hinctnt  = 12 ABSOLUTE bands, the same euro ranges everywhere
###   rounds 4+ : hinctnta = 10 NATIONAL deciles (within-country position)
### Rounds 1-3 are converted into each respondent's relative position in their
### own country-round income distribution, using weighted mid-rank
### percentiles, and then cut into deciles 1-10 so that the scale matches
### hinctnta. Rounds 4+ are left as the ESS delivers them.
###
###   P(band k) = [ W(< k) + 0.5 * W(= k) ] / W(total)
###   decile    = min(10, floor(10 * P) + 1)
###
### W() are sums of ESS post-stratification weights (pspwght; dweight if
### absent) within the country-round. Respondents in the same band share one
### value (mid-rank / Hazen convention for grouped data), so deciles do not
### hold exactly 10% each. Respondents with a missing weight get the
### country-round median. Missing income stays missing: the analysis sample
### does not change.
################################################################################

wtd_midrank <- function(x, w = NULL) {
  out <- rep(NA_real_, length(x))
  if (is.null(w)) w <- rep(1, length(x))
  w_ok <- !is.na(w) & w > 0
  if (any(w_ok)) w[!w_ok] <- stats::median(w[w_ok]) else w <- rep(1, length(x))
  ok <- !is.na(x)
  if (!any(ok)) return(out)
  agg  <- tapply(w[ok], x[ok], sum)
  vals <- as.numeric(names(agg)); o <- order(vals)
  vals <- vals[o]; agg <- as.numeric(agg)[o]
  P <- (cumsum(agg) - agg + 0.5 * agg) / sum(w[ok])
  out[ok] <- P[match(x[ok], vals)]
  out
}
pct_to_decile <- function(p) ifelse(is.na(p), NA_real_, pmin(10, floor(10 * p) + 1))

ess$ess_wt <- if ("pspwght" %in% names(ess)) as.numeric(ess$pspwght) else as.numeric(ess$dweight)
ess$income_raw <- coalesce(ess$hinctnt, ess$hinctnta)

grp   <- interaction(ess$cntry, ess$essround, drop = TRUE)
pct_w <- ave(seq_len(nrow(ess)), grp, FUN = function(i) wtd_midrank(ess$income_raw[i], ess$ess_wt[i]))
r1_3  <- ess$essround %in% 1:3

ess$income <- ifelse(r1_3, pct_to_decile(pct_w), ess$income_raw)   # 1-10 in every round

stopifnot(all(is.na(ess$income) | ess$income %in% 1:10),
          identical(is.na(ess$income), is.na(ess$income_raw)))
cat("\nSection 3 - harmonised income by round:\n")
print(table(ess$essround, ess$income, useNA = "ifany"))


################################################################################
### 4. SURVEY YEAR, INTERVIEW DATE AND REFERENCE ELECTION
###
### Vote recall refers to the last national election before the interview.
### Election dates per country-round come from Denis Cohen's ess-election-dates
### (https://github.com/denis-cohen/ess-election-dates), updated to round 11.
### When fieldwork straddles an election ("split" country-rounds), each
### respondent is matched by interview start date.
################################################################################

ess$essround.year <- c(2002, 2004, 2006, 2008, 2010, 2012, 2014, 2016, 2018, 2020, 2023)[ess$essround]

# Interview (start) date. Rounds 1-2: inwdd/inwmm/inwyr; 3-9: start date
# (inwdds/inwmms/inwyys); 10-11: inwds (date-time).
d1011 <- as.Date(ess$inwds)
ess <- ess %>% mutate(
  int.day   = case_when(essround < 3 ~ inwdd, essround <= 9 ~ inwdds, TRUE ~ as.numeric(format(d1011, "%d"))),
  int.month = case_when(essround < 3 ~ inwmm, essround <= 9 ~ inwmms, TRUE ~ as.numeric(format(d1011, "%m"))),
  int.year  = case_when(essround < 3 ~ inwyr, essround <= 9 ~ inwyys, TRUE ~ as.numeric(format(d1011, "%Y"))),
  int.date  = as.Date(paste(int.year, int.month, int.day, sep = "-"), optional = TRUE))

edates <- fread(f_in("2_ESS_election_dates.csv"), data.table = FALSE, encoding = "UTF-8") %>%
  transmute(cntry, essround = as.numeric(essround),
            recent_election        = as.Date(as.character(recent_election)),
            recent_election_split1 = as.character(recent_election_split1),
            recent_election_split1 = as.Date(ifelse(recent_election_split1 %in% c("", "NA"), NA_character_,
                                                    recent_election_split1)))
ess <- ess %>% left_join(edates, by = c("cntry", "essround"))

ess <- ess %>% mutate(election.date = case_when(
  int.date >  recent_election ~ recent_election,
  int.date <= recent_election ~ recent_election_split1,
  # ESS10: no interview date for AT, CY, DE, ES, LV, PL, SE (none is split)
  is.na(int.date) & essround == 10 & cntry %in% c("AT", "CY", "DE", "ES", "LV", "PL", "SE") ~ recent_election))

# Corrections to the election-date file:
#  - Cyprus, rounds 10-11: the file points to the 2018 presidential and to
#    non-parliamentary 2023/2024 dates; the reference parliamentary election
#    is 30 May 2021.
#  - Two typos: Belgium 26/06/2019 -> 26/05/2019; Slovenia 03/07/2018 -> 03/06/2018.
ess$election.date[ess$cntry == "CY" & ess$essround %in% 10:11] <- as.Date("2021-05-30")
ess$election.date[ess$cntry == "BE" & ess$election.date %in% as.Date("2019-06-26")] <- as.Date("2019-05-26")
ess$election.date[ess$cntry == "SI" & ess$election.date %in% as.Date("2018-07-03")] <- as.Date("2018-06-03")

ess$election.year <- as.integer(format(ess$election.date, "%Y"))
ess$isoyr <- paste0(ess$cntry, ess$election.year)
cat("\nSection 4 - respondents without a reference election:", sum(is.na(ess$election.date)), "\n")


################################################################################
### 5. PARTY FAMILIES
###
### (a) ESS party code -> Partyfacts id, with our crosswalk (v3). It extends
###     Hill's ESS-Partyfacts crosswalk to rounds 10-11 and corrects gaps and
###     mislinks; every ESS party code was checked against the ESS value labels.
### (b) Partyfacts id -> Manifesto Project party (MPDS2026a). Some Partyfacts
###     ids map to several Manifesto parties (renamings, splits). Each
###     respondent gets the Manifesto party that contested their reference
###     election:
###       1. the party whose election dates include the reference election;
###       2. else the one with the closest election BEFORE it;
###       3. else (all later) the earliest;
###       4. ties on the deciding criterion are left unclassified (NA).
###     A party whose reference election is not yet in MPDS2026a thus keeps the
###     family of its most recent coded election.
### (c) Party family (parfam) from the Manifesto Project, with one deviation:
###     Cyprus's DISY (Partyfacts 563), coded 70 by the Manifesto Project, is
###     coded 60 (conservative).
### (d) Parties that first won seats in an election not yet in MPDS2026a and
###     have no Manifesto record take their Chapel Hill Expert Survey family
###     (4_CHES_party_families.csv). Seat-less parties stay unclassified.
################################################################################

# Lithuania: the ESS asks three LT vote items (list, constituency, run-off).
# Only the list vote is comparable with the PR vote elsewhere, so LT codes are
# built from the list-vote items.
ess$party.vote.num[ess$cntry == "LT"] <- ess$lt_list[ess$cntry == "LT"]
ess$party.vote.ess <- ifelse(is.na(ess$party.vote.num), NA,
                             paste0(ess$cntry, "-", ess$essround, "-", ess$party.vote.num))

# (a) ESS -> Partyfacts
cw_ess_pf <- fread(f_in("3_ESS_partyfacts_crosswalk.csv"), data.table = FALSE, encoding = "UTF-8") %>%
  transmute(party.vote.ess = paste0(cntry, "-", essround, "-", ess_id),
            partyfacts_id  = suppressWarnings(as.numeric(partyfacts_id)),
            partyfacts_name) %>%
  filter(!is.na(partyfacts_id)) %>%
  distinct(party.vote.ess, .keep_all = TRUE)
ess <- ess %>% left_join(cw_ess_pf, by = "party.vote.ess")

# (b) Partyfacts -> Manifesto. fill = TRUE: the Partyfacts export has ragged
# rows further down; without it fread stops reading early.
cw_pf <- fread(f_in("partyfacts_external_parties_2026.csv", public = TRUE), data.table = FALSE, fill = TRUE)
cw_pf_cmp <- cw_pf %>%
  filter(dataset_key == "manifesto") %>%
  transmute(partyfacts_id = as.numeric(partyfacts_id),
            cmp_id = as.numeric(as.character(dataset_party_id))) %>%
  # Manifesto codes new since MPDS2024a that Partyfacts had not yet linked:
  bind_rows(data.frame(partyfacts_id = c(7349,  852,   9122),
                       cmp_id        = c(86711, 87063, 92435))) %>%
  # 7349 Mi Hazank -> 86711 Our Homeland Movement (HU 2022)
  # 852  Unity     -> 87063 New Unity (LV 2018; MPDS2026a moved it from 87062)
  # 9122 Civic Coalition (PL) -> 92435 Civic Platform (MPDS2026a dropped 92040)
  filter(!is.na(partyfacts_id), !is.na(cmp_id)) %>% distinct()
cat("\nSection 5 - Partyfacts-Manifesto links read:", nrow(cw_pf_cmp), "\n")

cmp_raw <- fread(f_in("MPDataset_MPDS2026a.csv", public = TRUE), data.table = FALSE)
cmp_edates <- cmp_raw %>%
  transmute(cmp_id = as.numeric(party),
            edate  = as.Date(as.character(edate), tryFormats = c("%d/%m/%Y", "%Y-%m-%d", "%m/%d/%Y"))) %>%
  filter(!is.na(cmp_id), !is.na(edate)) %>% distinct()
cmp_parfam <- cmp_raw %>% transmute(cmp_id = as.numeric(party), cmp_parfam = parfam) %>%
  distinct(cmp_id, .keep_all = TRUE)

# Reference date for the matching: the reference election, else the interview
# date, else mid-year of the round.
ess$.ref <- ess$election.date
ess$.ref[is.na(ess$.ref)] <- ess$int.date[is.na(ess$.ref)]
ess$.ref[is.na(ess$.ref)] <- as.Date(paste0(ess$essround.year[is.na(ess$.ref)], "-06-30"))

lookup <- ess %>%
  filter(!is.na(partyfacts_id)) %>% distinct(partyfacts_id, ref_date = .ref) %>%
  inner_join(cw_pf_cmp, by = "partyfacts_id", relationship = "many-to-many") %>%
  left_join(cmp_edates, by = "cmp_id", relationship = "many-to-many") %>%
  mutate(gap  = as.numeric(ref_date - edate),
         tier = case_when(!is.na(gap) & gap == 0 ~ 1L,   # contested the reference election
                          !is.na(gap) & gap >  0 ~ 2L,   # closest earlier election
                          !is.na(gap) & gap <  0 ~ 3L,   # only later elections
                          TRUE ~ 4L),
         dist = case_when(tier == 1L ~ 0, tier == 2L ~ gap, tier == 3L ~ -gap, TRUE ~ Inf)) %>%
  group_by(partyfacts_id, ref_date, cmp_id) %>%
  summarise(tier = min(tier), dist = min(dist[tier == min(tier)]), .groups = "drop") %>%
  group_by(partyfacts_id, ref_date) %>%
  mutate(best = tier == min(tier) & dist == min(dist[tier == min(tier)])) %>%
  summarise(n_candidates = n_distinct(cmp_id),
            cmp_id = if (n_distinct(cmp_id[best]) == 1) first(cmp_id[best]) else NA_real_,
            .groups = "drop") %>%
  mutate(cmp_ambiguous = n_candidates > 1 & is.na(cmp_id))

n0 <- nrow(ess)
ess <- ess %>%
  left_join(lookup %>% select(partyfacts_id, .ref = ref_date, cmp_id, cmp_ambiguous),
            by = c("partyfacts_id", ".ref")) %>%
  left_join(cmp_parfam, by = "cmp_id")
stopifnot(nrow(ess) == n0)
cat("  respondents left unclassified by rule 4 (ambiguous):", sum(ess$cmp_ambiguous %in% TRUE), "\n")

# (c) Cyprus DISY
disy <- ess$partyfacts_id %in% 563 & ess$cmp_parfam %in% 70
ess$cmp_parfam[disy] <- 60
cat("  DISY recoded 70 -> 60:", sum(disy), "respondents\n")
ess$parfam_source <- ifelse(is.na(ess$cmp_parfam), NA_character_, "CMP")

# (d) CHES fallback (4_CHES_party_families.csv)
ches_fb <- fread(f_in("4_CHES_party_families.csv"), data.table = FALSE, encoding = "UTF-8") %>%
  filter(!is.na(parfam)) %>%
  transmute(party.vote.ess = paste0(cntry, "-", essround, "-", ess_id),
            .ref = as.Date(election), ches_parfam = as.numeric(parfam))
stopifnot(!anyDuplicated(ches_fb[, c("party.vote.ess", ".ref")]))
ess <- ess %>% left_join(ches_fb, by = c("party.vote.ess", ".ref"))
stopifnot(nrow(ess) == n0)
fb <- is.na(ess$cmp_parfam) & !is.na(ess$ches_parfam)
ess$cmp_parfam[fb]    <- ess$ches_parfam[fb]
ess$parfam_source[fb] <- "CHES"
cat("  party family from CHES:", sum(fb), "respondents\n")
ess <- ess %>% select(-ches_parfam, -.ref)


################################################################################
### 6. COUNTRY SELECTION AND FINAL DATASET
###
### Countries set in KEEP_COUNTRIES (section 0). The article's sample: EU
### member states + the UK, excluding Croatia (not an EU member before 2013),
### Luxembourg and Romania (too few rounds). 24 countries.
################################################################################

countries <- c(AT = "Austria", BE = "Belgium", BG = "Bulgaria", CY = "Cyprus", CZ = "Czechia",
               DE = "Germany", DK = "Denmark", EE = "Estonia", GR = "Greece", ES = "Spain",
               FI = "Finland", FR = "France", HU = "Hungary", IE = "Ireland", IT = "Italy",
               LT = "Lithuania", LV = "Latvia", MT = "Malta", NL = "Netherlands", PL = "Poland",
               PT = "Portugal", SE = "Sweden", SI = "Slovenia", SK = "Slovakia", GB = "United Kingdom",
               # other ESS countries (outside the article's sample)
               AL = "Albania", CH = "Switzerland", HR = "Croatia", IL = "Israel", IS = "Iceland",
               LU = "Luxembourg", ME = "Montenegro", MK = "North Macedonia", NO = "Norway",
               RO = "Romania", RS = "Serbia", RU = "Russia", TR = "Turkey", UA = "Ukraine",
               XK = "Kosovo")

keep <- if (is.null(KEEP_COUNTRIES)) unique(ess$cntry) else KEEP_COUNTRIES
df <- ess %>%
  filter(cntry %in% keep) %>%
  mutate(country_name = ifelse(cntry %in% names(countries), unname(countries[cntry]), cntry)) %>%
  arrange(essround, cntry, idno) %>%
  select(idno, cntry, country_name, essround, essround.year, int.date,
         # socio-demographics
         female, age, age.group, eduyrs, edulvl, class16_r, class8_r, class5_r,
         income, income_raw, ess_wt, uempla, uempli, domicil, lrscale,
         # vote
         vote, election.date, election.year, isoyr, party.vote.ess,
         partyfacts_id, partyfacts_name, cmp_id, cmp_ambiguous, cmp_parfam, parfam_source,
         # user-chosen variables (EXTRA_VARS)
         any_of(EXTRA_VARS))

stopifnot(!anyDuplicated(df[, c("essround", "cntry", "idno")]))

cat("\nSection 6 - final dataset:", nrow(df), "respondents,", n_distinct(df$cntry), "countries\n")
cat("  party family, all respondents:\n"); print(table(df$cmp_parfam, df$parfam_source, useNA = "ifany"))
cat("  voters with a party family:",
    sum(df$vote %in% 1 & !is.na(df$cmp_parfam) & !df$cmp_parfam %in% c(98, 999)), "\n")

out_file <- file.path(PROJECT_DIR, "5_ESS_harmonised.csv")
fwrite(df, out_file)
cat("\nWritten:", out_file, "\n")
sink()
