# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# 04_SELECTION CRITERIA   ###########
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# Clear
rm(list = ls())

# Apply selection criteria for analysis
# This script will not run on its own - it only exists 
#  to be sourced in other scripts

# For data manipulations
packages <- c(
  "broom",
  "dplyr",
  "tidyr",
  "here",
  "ggplot2",
  "summarytools",
  "openxlsx"
  )
for (i in packages) {
  if(!require(i, character.only = TRUE)) install.packages(i)
}

# Load the data
load("Workspace/Create_Cleaned_Data002 (2026-11-02).RData")

# All data: 18652
dim(dat_raw)
n_distinct(dat_raw$studyid_adm)

# Remove under 5 years in Tanzania: 6063
dat_tz <- subset(dat_raw, country_adm == "Tanzania")
n_distinct(dat_tz$studyid_adm)

under5_years <- subset(dat_tz, studygroup_adm %in% c("< 6 months", "6 months to < 5 years"))
dat_raw <- subset(dat_raw, !(studyid_adm %in% under5_years$studyid_adm))

# Remaining: 12589
message("Screened: ", n_distinct(dat_raw$studyid_adm), " children")

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# ELIGIBILITY CRITERIA      #########
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# # Admitted to the hospital with a proven or suspected infection: n = 5607
# infection_exclude <- subset(dat_clean, infection_adm == "No")
# infection_exclude %>% 
#   select(studyid_adm, redcap_event_name, infection_adm) 
# n_distinct(infection_exclude$studyid_adm)
# 
# dat_clean <- subset(dat_clean, infection_adm != "No"|is.na(infection_adm))
# n_distinct(dat_clean$studyid_adm)
# 
# # Eligible age: 
# any(is.na(dat_clean$ageadmit_adm))
# sum(is.na(dat_clean$ageadmit_adm))
# age_exclude <- subset(dat_clean, ageadmit_adm == "No")
# dat_clean <- subset(dat_clean, ageadmit_adm != "No" | is.na(ageadmit_adm))
# n_distinct(dat_clean$studyid_adm)
# n_distinct(age_exclude)
# 

# # Testing data: 
# table(dat_clean$site_adm)
# sum(is.na(dat_clean$site_adm))
# 
# site_exclude <- subset(dat_clean, site_adm == "Testing")
# dat_clean <- subset(dat_clean, site_adm != "Testing"|is.na(site_adm))
# dat_clean$site_adm <- droplevels(dat_clean$site_adm)
# unique(dat_clean$site_adm)
# n_distinct(dat_clean$studyid_adm)
# n_distinct(site_exclude$studyid_adm)

# # Consent form obtained: 
# table(dat_clean$consentobtained_adm)
# consent_exclude <- subset(dat_clean, consentobtained_adm == "No")
# dat_clean <- subset(dat_clean, consentobtained_adm == "Yes"|is.na(consentobtained_adm))
# n_distinct(dat_clean$studyid_adm) 
# n_distinct(consent_exclude$studyid_adm)

# Check other exclusion: 
# table(dat_clean$exclusionother_adm)
# other_exclusion <- table(dat_clean %>% 
#                            group_by(studyid_adm) %>% 
#                            slice(1) %>% 
#                            pull(exclusionother_adm))
# dat_clean <- subset(dat_clean, exclusionother_adm == "None apply"|is.na(exclusionother_adm))
# n_distinct(dat_clean$studyid_adm)

# Enrollment: 3798
# Using the cleaned data
nrow(dat_clean)
message("Enrolled: ", n_distinct(dat_clean$studyid_adm), " children")

# In hospital death: 62
inhospital_outcome <- table(dat_clean$death_dis)
inhospital_death <- subset(dat_clean, death_dis == "Yes")
n_distinct(inhospital_death$studyid_adm)
message("Inhopistal_death: ", n_distinct(inhospital_death$studyid_adm), " children")

dat_clean <- subset(dat_clean, !(studyid_adm %in% inhospital_death$studyid_adm))
n_distinct(dat_clean$studyid_adm)
message("Remaining for post discharge analysis: ", n_distinct(dat_clean$studyid_adm), " children")

# Discharged Alive: 3734  
# discharge_status <- table(dat_clean$dischstatus_dis, useNA = "always")
# routine_discharge <- subset(dat_clean, dischstatus_dis == "Routine discharge")
# message("Discharge Alive: ", n_distinct(routine_discharge$studyid_adm), " Children")
# 
# dat_clean <- subset(dat_clean, (studyid_adm %in% routine_discharge$studyid_adm))
# n_distinct(dat_clean$studyid_adm)

# Check these ids with healthstatus_fol = child died, death_dis and dischstatus_dis missing
# "0002-2E-RN-502" "0002-3F-MK-944" "0002-3F-ZK-761" "0002-3F-ZK-858"

# Inspect all categories of dischstatus_dis and death_dis
dat_clean |> 
  distinct(studyid_adm, .keep_all  =  TRUE) |> 
  count(death_dis, dischstatus_dis_new)

discharged_live <- subset(dat_clean, !is.na(death_dis) | death_dis != "Yes")
n_distinct(discharged_live$studyid_adm)

dat_clean <- subset(dat_clean, studyid_adm %in% discharged_live$studyid_adm)
message("Discharged Alive: ", n_distinct(dat_clean$studyid_adm), " children") 

# Lost to followup after discharge: 0
table(dat_clean$lost_followup)
ltfu_exclude <- subset(dat_clean, lost_followup == "Yes")
nrow(ltfu_exclude)
message("Lost to folloup: ", nrow(ltfu_exclude))

dat_clean <- subset(dat_clean, !(studyid_adm %in% ltfu_exclude$studyid_adm))
n_distinct(dat_clean$studyid_adm)

# Identify Post-Discharge Deaths (at 2, 4, or 6 months)
pd_outcome <- subset(
  dat_clean, redcap_event_name %in% c("2 month discharge", "4 month discharge", "6 month discharge") &
    healthstatus_fol_new == "Died")
n_distinct(pd_outcome$studyid_adm)

# Participants with 6-Months of Follow-Up complete: 3090
# Keep Participants with Complete 6-Month Follow-Up OR Who Died Post-Discharge
# After updating more children have 6-Month Follow-Up complete from 3090 to 3366
table(dat_clean$redcap_event_name, useNA = "ifany")
six_month_complete <- subset(dat_clean, redcap_event_name == "6 month discharge")
dat_clean <- subset(dat_clean, studyid_adm %in% c(six_month_complete$studyid_adm, pd_outcome$studyid_adm))
n_distinct(dat_clean$studyid_adm) 

# Post discharge outcome
table(dat_clean$healthstatus_fol_new, useNA = "ifany")
dat_clean$pd_outcome <- ifelse(dat_clean$healthstatus_fol_new == "Died", 1, 0) 
child_outcome <- table(dat_clean$pd_outcome, useNA = "ifany")
print(child_outcome)
cat("Survived: 3239 | Died: 127") # Previous cat("Survived: 2967 | Died: 123")


