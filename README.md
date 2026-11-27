# ess-party-support

**Party families for vote recall in the European Social Survey, rounds 1–11 (2002–2023).**

R code that links each ESS respondent's reported vote in the last national election to the party they voted for and its party family. For each respondent it identifies the reference national election, then links the party to Partyfacts, to the Manifesto Project party that contested that election (MPDS2026a) and, for parties the Manifesto Project has not yet coded, to the Chapel Hill Expert Survey.

The output is a respondent-level cumulative ESS dataset that also includes:

- **household income harmonised across rounds**, bridging the 2008 change in the ESS income question;
- **Oesch social class** (16, 8 and 5 classes) from ISCO-88 and ISCO-08;
- basic socio-demographics and left–right self-placement.

Any other ESS variable (e.g. trust in institutions, satisfaction with democracy) can be added to the output by listing it in `EXTRA_VARS` at the top of the script.

The code was developed for Caihuelas Navajas, Tirado Castro and Mayoral, "Legitimacy Under Pressure: Dynamics of Trust in the European Union Amid Polycrisis", *European Union Politics*. The full replication materials for the article are published with it. This repository makes the data preparation available on its own for other research.

## Credits

This work **builds on and extends Sophie E. Hill's [ess-cumulative](https://github.com/sophieehill/ess-cumulative)** (MIT licence), which built a cumulative ESS dataset for rounds 1–9 with basic demographics and vote intention. It also builds on:

- Sophie E. Hill's [ess-partyfacts-crosswalk](https://github.com/sophieehill/ess-partyfacts-crosswalk), which links ESS party codes to Partyfacts. It is itself based on the original ESS–Partyfacts links, with contributions by Ryohei Mogi.
- Denis Cohen's [ess-election-dates](https://github.com/denis-cohen/ess-election-dates), which gives the reference election for each ESS country-round (from ParlGov).
- Daniel Oesch's [ESS syntax](https://people.unil.ch/danieloesch/scripts/) for his class schema.
- [Partyfacts](https://partyfacts.herokuapp.com) (Döring & Regel 2019), the [Manifesto Project](https://manifesto-project.wzb.eu) (Lehmann et al. 2026) and the [Chapel Hill Expert Survey](https://www.chesdata.eu) (Rovny et al. 2025).

If you use this code, please cite these sources as well as the article (see "How to cite").

### What is new relative to ess-cumulative

- **ESS rounds 10 and 11** (ess-cumulative covers rounds 1–9), including the new interview-date format of these rounds.
- **Party linkage by reference election.** ess-cumulative links each Partyfacts id to all its Manifesto parties and then attaches party information by matching the Manifesto party and the election year. A Partyfacts id that maps to several Manifesto parties (renamings, splits) therefore produces several rows per respondent, and a party is left without a family whenever its election is not (yet) in the Manifesto data or two elections fall in the same year. Here each respondent gets exactly one Manifesto party, the one that contested their reference election, and a party whose election is not yet coded keeps the family of its most recent coded election.
- **Party families from MPDS2026a**, with a documented CHES fallback for parties that first won seats in elections the Manifesto Project has not yet coded, and one documented deviation (Cyprus's DISY).
- **An extended and checked ESS–Partyfacts crosswalk.** It covers rounds 10–11, and every ESS party code for the 24 countries of the article was checked against the ESS value labels, filling gaps and correcting mislinks (e.g. Lithuania, Latvia, Hungary's Fidesz-KDNP, France's UMP, shifted codes in Belgium and Italy).
- **Lithuania:** the ESS asks three vote items there (list, constituency, run-off); only the list vote is used, as it is the one comparable with the PR vote elsewhere.
- **Household income**, which ess-cumulative does not include, harmonised across the 2008 change from absolute income bands to national deciles (see below).
- **Oesch social class from Oesch's own syntax**, which uses occupation together with employment status (self-employment and number of employees), in 16, 8 and 5 classes. ess-cumulative assigns classes from occupation alone through ISCO crosswalks.
- **Further covariates:** years of education, unemployment, place of residence and left–right self-placement, plus any ESS variable listed in `EXTRA_VARS`.
- **The election-date file updated to round 11**, with corrections (Cyprus rounds 10–11, two date typos).

## Files

```
1_ESS_harmonisation.R            the harmonisation script
2_ESS_election_dates.csv         reference national election for each ESS country-round
3_ESS_partyfacts_crosswalk.csv   ESS party codes (country × round × code) -> Partyfacts ids
4_CHES_party_families.csv        CHES party families for parties outside the Manifesto data
public_data/                     public sources to download (not included, see below)
```

Running the script writes `5_ESS_harmonised.csv` and a log, `output/1_harmonisation_log.txt`, with checks and sample counts.

## How to run

1. Download the public sources into `public_data/` under these names:

   | File | Source |
   |---|---|
   | `ESS_allrounds.sav` | ESS Data Portal (https://ess.sikt.no), rounds 1–11 as one multi-round file. Variables: `essround idno cntry inw* gndr agea eduyrs edulvlb emplno emplrel uempla uempli domicil iscoco isco08 prtv* lrscale vote hinctnt hinctnta pspwght dweight`, plus any variable you list in `EXTRA_VARS` |
   | `partyfacts_external_parties_2026.csv` | Partyfacts, "external parties" link table |
   | `MPDataset_MPDS2026a.csv` | Manifesto Project Dataset, version 2026a |

   We used these ESS editions: ESS1 6.7, ESS2 3.6, ESS3 3.7, ESS4 4.6, ESS5 3.5, ESS6 2.6, ESS7 2.3, ESS8 2.3, ESS9 3.2, ESS10 3.2, ESS10 self-completion 3.1, ESS11 2.0. Later editions should work, but may change individual codes.

2. Open `1_ESS_harmonisation.R` in R (4.3 or later) and set at the top:
   - `PROJECT_DIR`: this folder;
   - `KEEP_COUNTRIES`: the countries to keep. The default is the article's 24-country sample (EU member states plus the UK, without Croatia, Luxembourg and Romania). Set it to `NULL` for every ESS country.
   - `EXTRA_VARS`: any other ESS variables to carry through unchanged, e.g. `c("trstep", "trstprl", "stfdem")`. They must be in your ESS download; the script warns about any that are not.

3. Run it (a few minutes). Packages: `dplyr`, `tidyr`, `data.table`, `haven`; they are installed automatically if missing.

## Output variables

One row per respondent, identified by `essround` × `cntry` × `idno`.

| Variable | Description |
|---|---|
| `idno`, `cntry`, `country_name`, `essround`, `essround.year` | Respondent id, country, ESS round, survey year (2002 … 2020, 2023) |
| `int.date` | Interview (start) date |
| `female` | 1 = female, 0 = male |
| `age`, `age.group` | Age in years; age bands |
| `eduyrs`, `edulvl` | Years of education; ES-ISCED level (1–5) |
| `class16_r`, `class8_r`, `class5_r` | Oesch class schema, 16 / 8 / 5 classes |
| `income` | Household income: position in the national distribution, deciles 1–10, harmonised across rounds |
| `income_raw` | ESS income as delivered: 12 absolute bands (rounds 1–3) or 10 national deciles (rounds 4–11) |
| `ess_wt` | ESS post-stratification weight (`pspwght`) |
| `uempla`, `uempli` | Unemployed, actively / not actively looking for a job (1/0) |
| `domicil` | Place of residence, 1 big city … 5 farm or home in the countryside |
| `lrscale` | Left–right self-placement, 0–10 |
| `vote` | Voted in the last national election (ESS coding) |
| `election.date`, `election.year`, `isoyr` | Reference national election for the vote-recall question |
| `party.vote.ess` | Party voted for, as `country-round-ESS code` |
| `partyfacts_id`, `partyfacts_name` | Partyfacts party |
| `cmp_id`, `cmp_ambiguous` | Manifesto Project party matched to the reference election; TRUE where several tie (left unclassified) |
| `cmp_parfam` | Party family: 10 ecological, 20 socialist/other left, 30 social democratic, 40 liberal, 50 Christian democratic, 60 conservative, 70 nationalist/radical right, 80 agrarian, 90 ethnic/regional, 95 special issue, 98 alliances |
| `parfam_source` | `CMP` (Manifesto Project) or `CHES` |
| *`EXTRA_VARS`* | Any variables listed in `EXTRA_VARS`, as in the ESS |

## Harmonisation choices

- **Household income.** Rounds 1–3 measure 12 absolute income bands, identical in every country; rounds 4–11 measure national deciles. For rounds 1–3, each band is converted into the respondent's position in their own country-round income distribution: a weighted mid-rank percentile, P = [W(<k) + 0.5·W(=k)] / W, cut into deciles. Rounds 4–11 are unchanged. Respondents in the same band share one value, so early-round deciles do not hold exactly 10% each.
- **Social class.** Oesch's rules, applied to ISCO-88 (rounds 1–5) and ISCO-08 (rounds 6–11). Not built for France (rounds 1–2) and Hungary (round 2), where employment relation was not asked.
- **Reference election.** The last national election before the interview. Where fieldwork straddles an election, respondents are matched by interview date.
- **Party families.** ESS code → Partyfacts → the Manifesto party that contested the reference election. If several match, the rule is: the exact election, else the closest earlier one, else the earliest later one; ties are left unclassified. A party whose reference election is not yet in MPDS2026a keeps the family of its most recent coded election. Parties that first won seats in an uncoded election take their CHES family (`4_CHES_party_families.csv`); seat-less parties stay unclassified. One deviation from the Manifesto Project: Cyprus's DISY is coded 60 (conservative) rather than 70.

## Coverage and caveats

- **The crosswalk corrections were checked for the 24 countries of the article.** For other ESS countries, party links come from Hill's crosswalk as extended here, and have not been checked to the same standard. Some countries (e.g. Albania, Kosovo, Montenegro, North Macedonia, Romania, Serbia) have no party links.
- New ESS rounds or editions need new rows in `2_ESS_election_dates.csv` and `3_ESS_partyfacts_crosswalk.csv`. Party families for new elections depend on the Manifesto Project and Partyfacts versions used.
- Corrections and additions are welcome: open an issue or a pull request.
- ESS11 editions after 2.0 add Bulgaria, Estonia and Latvia (and other countries). The election dates and the crosswalk do not yet cover these country-rounds, so their voters are left without a party family.

## How to cite

Please cite the article for which the code was developed:

- Caihuelas Navajas B, Tirado Castro A and Mayoral JA (forthcoming) Legitimacy under pressure: Dynamics of trust in the European Union amid polycrisis. *European Union Politics*.

Please also cite the work this code builds on:

- Hill SE (2020) ess-cumulative: Code to build a cumulative dataset from European Social Survey Rounds 1–9. GitHub. Available at: https://github.com/sophieehill/ess-cumulative.
- Hill SE (2021) ESS Partyfacts crosswalk. GitHub. Available at: https://github.com/sophieehill/ess-partyfacts-crosswalk.
- Cohen D ([year]) ess-election-dates. GitHub. Available at: https://github.com/denis-cohen/ess-election-dates.
- Oesch D (2006) *Redrawing the Class Map: Stratification and Institutions in Britain, Germany, Sweden and Switzerland*. Basingstoke: Palgrave Macmillan.

and the data sources:

- European Social Survey European Research Infrastructure (ESS ERIC). Cite each ESS round and edition you use, as indicated on the ESS Data Portal (https://ess.sikt.no). This code was developed with: ESS1 ed. 6.7 (DOI: 10.21338/ess1e06_7), ESS2 ed. 3.6 (DOI: 10.21338/ess2e03_6), ESS3 ed. 3.7 (DOI: 10.21338/ess3e03_7), ESS4 ed. 4.6 (DOI: 10.21338/ess4e04_6), ESS5 ed. 3.5 (DOI: 10.21338/ess5e03_5), ESS6 ed. 2.6 (DOI: 10.21338/ess6e02_6), ESS7 ed. 2.3 (DOI: 10.21338/ess7e02_3), ESS8 ed. 2.3 (DOI: 10.21338/ess8e02_3), ESS9 ed. 3.2 (DOI: 10.21338/ess9e03_2), ESS10 ed. 3.2 (DOI: 10.21338/ess10e03_2), ESS10 Self-completion ed. 3.1 (DOI: 10.21338/ess10sce03_1) and ESS11 ed. 2.0 (DOI: 10.21338/ess11e02_0).
- Döring H and Regel S (2019) Party Facts: A database of political parties worldwide. *Party Politics* 25(2): 97–109.
- Lehmann P, Franzmann S, Al-Gaddooa D, et al. (2026) The Manifesto Data Collection. Manifesto Project (MRG/CMP/MARPOR). Version 2026a. Berlin: Wissenschaftszentrum Berlin für Sozialforschung (WZB) / Göttingen: Institut für Demokratieforschung (IfDem). DOI: 10.25522/manifesto.mpds.2026a.
- Rovny J, Polk J, Bakker R, et al. (2025) The 2024 Chapel Hill Expert Survey on political party positioning in Europe: Twenty-five years of party positional data. *Electoral Studies* 97.
- Jolly S, Bakker R, Hooghe L, et al. (2022) Chapel Hill Expert Survey trend file, 1999–2019. *Electoral Studies* 75: 102420. (Used for one party classified with the 2019 wave.)

## Licence

The code is released under the MIT licence (see `LICENSE`). It includes code adapted from Sophie E. Hill's ess-cumulative, also MIT-licensed, whose copyright notice is kept in `LICENSE`.

`2_ESS_election_dates.csv` extends Denis Cohen's ess-election-dates, and `3_ESS_partyfacts_crosswalk.csv` extends Sophie E. Hill's ess-partyfacts-crosswalk; please credit them when you use these files. `4_CHES_party_families.csv` is an original classification by the author.

ESS data are not redistributed here; they are available from the ESS under CC BY-NC-SA 4.0.

## Contact

Berta Caihuelas Navajas, Universidad Carlos III de Madrid: bcaihuel@clio.uc3m.es
