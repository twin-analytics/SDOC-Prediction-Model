# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# 04_SELECTION CRITERIA   ############
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# Clear
rm(list = ls())

# Apply selection criteria for analysis
# This script will not run on its own - it only exists 
#  to be sourced in other scripts

# For data manipulations
packages <- c(
  "broom",
  "here",
  "ggplot2",
  "summarytools",
  "openxlsx"
  )
for (i in packages) {
  if(!require(i, character.only = TRUE)) install.packages(i)
}

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# ELIGIBILITY CRITERIA      #########
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
load("Workspace/Create_Cleaned_Data002 (2026-11-02).RData")

# All data
dat_raw_full <- dat_raw
n_distinct(dat_raw_full$studyid_adm)

dat_child <- dat_raw_full |> 
  filter(studyid_adm %in% dat_raw_full$studyid_adm)
n_distinct(dat_child$studyid_adm)

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# ELIGIBILITY CRITERIA      #########
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# Remove under 5 years in Tanzania: 9654 children
dat_tz <- subset(dat_child, country_adm == "Tanzania")
n_distinct(dat_tz$studyid_adm)
table(dat_tz$studygroup_adm, useNA = "ifany")

under5_years <- subset(dat_tz, studygroup_adm %in% c("< 6 months", "6 months to < 5 years"))
dat_child <- subset(dat_child, !(studyid_adm %in% under5_years$studyid_adm))
n_distinct(dat_child$studyid_adm) 
table(dat_child$studygroup_adm)

# Drop unused factor levels
dat_child$studygroup_adm <- droplevels(dat_child$studygroup_adm)
table(dat_child$studygroup_adm)

# After removing under in Tanzania
death_check <- dat_child |> 
  group_by(studyid_adm) |> 
  # Filter only to rows where a community death was actively recorded
  filter(
    redcap_event_name == "2 month discharge" & healthstatus_fol == "Child died"|
      redcap_event_name == "4 month discharge" & healthstatus_fol == "Child died"|
      redcap_event_name == "6 month discharge" & healthstatus_fol == "Child died"
  )
# Verify
nrow(death_check)

# Total Screened
Total_screened <- n_distinct(dat_child$studyid_adm)
print(Total_screened)

# Admitted to the hospital with a proven or suspected infection: n = 5607
infection_exclude <- subset(dat_child, infection_adm == "No")
infection_exclude %>% 
  select(studyid_adm, redcap_event_name, infection_adm) 
n_distinct(infection_exclude$studyid_adm)

dat_child <- subset(dat_child, infection_adm != "No"|is.na(infection_adm))
n_distinct(dat_child$studyid_adm)

# Eligible age: 
any(is.na(dat_child$ageadmit_adm))
sum(is.na(dat_child$ageadmit_adm))
age_exclude <- subset(dat_child, ageadmit_adm == "No")
dat_child <- subset(dat_child, ageadmit_adm != "No" | is.na(ageadmit_adm))
n_distinct(dat_child$studyid_adm)
n_distinct(age_exclude)

# Pilot data: 
any(is.na(dat_child$is_pilot_adm))
sum(is.na(dat_child$is_pilot_adm))

pilot_exclude <-subset(dat_child, is_pilot_adm == "Yes")
dat_child <- subset(dat_child, is_pilot_adm != "Yes"|is.na(is_pilot_adm))
n_distinct(dat_child$is_pilot_adm)
n_distinct(dat_child$studyid_adm)
n_distinct(pilot_exclude$studyid_adm)

# Testing data: 
table(dat_child$site_adm)
sum(is.na(dat_child$site_adm))

site_exclude <- subset(dat_child, site_adm == "Testing")
dat_child <- subset(dat_child, site_adm != "Testing"|is.na(site_adm))
dat_child$site_adm <- droplevels(dat_child$site_adm)
unique(dat_child$site_adm)
n_distinct(dat_child$studyid_adm)
n_distinct(site_exclude$studyid_adm)

# Consent form obtained: 
table(dat_child$consentobtained_adm)
consent_exclude <- subset(dat_child, consentobtained_adm == "No")
dat_child <- subset(dat_child, consentobtained_adm == "Yes"|is.na(consentobtained_adm))
n_distinct(dat_child$studyid_adm) 
n_distinct(consent_exclude$studyid_adm)

# Check other exclusion: 
table(dat_child$exclusionother_adm)
other_exclusion <- table(dat_child %>% 
                           group_by(studyid_adm) %>% 
                           slice(1) %>% 
                           pull(exclusionother_adm))
dat_child <- subset(dat_child, exclusionother_adm == "None apply"|is.na(exclusionother_adm))
n_distinct(dat_child$studyid_adm)
message("Enrolled: ", n_distinct(dat_child$studyid_adm))

# In hospital death
table(dat_child$death_dis)
child_died <- subset(dat_child, death_dis == "Yes")
n_distinct(child_died$studyid_adm)
message("Inhopistal_death: ", n_distinct(child_died$studyid_adm))

# child_died_exclude <- subset(dat_child, !(healthstatus_fol == "Child died")) 
dat_child <- subset(dat_child, !(studyid_adm %in% child_died$studyid_adm))
n_distinct(dat_child$studyid_adm)
message("Remaining for post discharge analysis: ", n_distinct(dat_child$studyid_adm))

# Discharged Alive
table(dat_child$dischstatus_dis, useNA = "always")
routine_discharge <- subset(dat_child, dischstatus_dis == "Routine discharge")
message("Routine Discharge: ", n_distinct(routine_discharge$studyid_adm))

dat_child <- subset(dat_child, (studyid_adm %in% routine_discharge$studyid_adm))
n_distinct(dat_child$studyid_adm)

# Lost to followup after discharge:
table(dat_child$lost_to_followup_complete, useNA = "ifany")
ltfu_complete <- subset(dat_child, lost_to_followup_complete == "Complete")
nrow(ltfu_complete)

# ltfu_exclude <- subset(dat_child, is.na(dat_child$redcap_event_name))
# nrow(ltfu_exclude)

table(dat_child$lost_followup)
ltfu_exclude <- subset(dat_child, lost_followup == "Yes")
nrow(ltfu_exclude)
message("Lost to folloup: ", nrow(ltfu_exclude))

dat_child <- subset(dat_child, !(studyid_adm %in% ltfu_exclude$studyid_adm))
n_distinct(dat_child$studyid_adm)

# Participants with 6 months of followup complete
table(dat_child$redcap_event_name)
six_month_complete <- subset(dat_child, redcap_event_name == "6 month discharge")
nrow(six_month_complete)
n_distinct(six_month_complete$studyid_adm)

# Post discharge outcome
table(dat_child$healthstatus_fol, useNA = "ifany")
dat_child <- dat_child[order(dat_child$studyid_adm, dat_child$healthstatus_fol == "Child died", decreasing = TRUE), ]
dat_child_final <- dat_child[!duplicated(dat_child$studyid_adm), ]
dat_child_final$pd_outcome <- ifelse(dat_child_final$healthstatus_fol == "Child died", 1, 0) 
child_outcome <- table(dat_child_final$pd_outcome, useNA = "ifany")
print(child_outcome)
cat("Post discharge survived (1) = 3283 | Post discharge died (0) = 87 /n")
