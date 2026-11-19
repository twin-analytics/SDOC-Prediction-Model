# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# RISK PREDICTION MODEL FOR OLDER CHILDREN   -------      
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# Create baseline models for predicting post-discharge outcomes 

# load the required packages
# For data manipulations
library(tidyverse)
library(Hmisc)
library(openxlsx)
library(summarytools)

# For missing data imputation
library(VIM)

# For machine learning
library(caret)
library(pROC)
library(PRROC)
library(DescTools)
library(MLmetrics)
library(performanceEstimation)

# For parallel processing
library(parallel)
library(doParallel)

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# LOAD DATA               ###########
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

source("Scripts/04_selection_Criteria.R")

# Analysis date
analysis_date <- "2026-11-16"

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# HELPER FUNCTIONS          #########
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# Helper function to produce all summary stats for ML models
# ROC, sensitivity, specificity, accuracy, kappa, AUC, precision and recall
allStats <- function(...) { 
  c(twoClassSummary(...),
    defaultSummary(...),
    prSummary(...))
}


# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# POTENTIAL PREDICTORS          -----
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# Social demographics variables  ----
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

sociodemographics <- c(
  "sesindex_sum",
  "sex_adm",
  "childedu_adm",
  "agecalc_adm_new",           
  "caregiver_adm",
  "caregiversex_adm",
  "caregivermarried_adm",
  "priorhealth_adm",
  "priorcare_adm",
  "momalive_adm",
  "momage_adm",
  "momedu_adm",
  "momhiv_adm_new",             
  
  # Household, Access & Environment
  "householdsize_adm",
  "alivechildren_adm",
  "deadchildren_adm",
  "travelmethod_adm_new",      
  "traveldist_adm",
  "watersource_adm",
  "waterpure_adm",
  "food_adm",
  "bednet_adm",
  "toilettype_adm"
)
  
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# Admission Variables           -----
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~  
  
  admission = c(
    "isreferral_adm",       
    "bcgscar_adm",          # BCG vaccination scar present
    "priorweekabx_adm",     # Used antibiotics in the past week
    "priorweekantimal_adm", # Used antimalarials in the past week
    "comorbidity_adm_5"     # Sickle cell disease
  )
  
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# Clinical Variables           -----
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ 
  
 clinical = c(
    "height_cm_adm",   # Height (cm)
    "weight_kg_adm",   # Weight (kg)
    "muac_mm_adm",     # MUAC (mm)
    "temp_c_adm",      # Axillary temperature (Celsius)

    "respdistress_adm", # Severe respiratory distress
    "caprefill_adm",    # Capillary refill >= 3 seconds
    "jaundice_adm",     # Evidence of jaundice
    "pallorcojunc_adm",
    "swelling_adm",
    "bloodtransfuse_adm",
    "urinecolor_adm",
    "dehydration_adm",  # Dehydration signs (Note: 34.1% missingness)
    "rr_brpm_app_adm",  # Replace with rr_zscore_adm once computed
    "hr_bpm_adm",       # Replace with hr_zscore_adm once computed
    #"temp_c_adm",
    "spo2_adm",
    "hypoxia", 
    # "bcgscar_adm",
    #"caprefill_adm",
    "dehydration_who",
    "feedingstatus_adm",
    "coma_score_cat",
    "priorhosp_adm_new",
    
    # Presenting Symptoms
    "symptoms_adm_1",  # Rash
    "symptoms_adm_2",  # Cough < 14 days
    "symptoms_adm_3",  # Cough >= 14 days
    "symptoms_adm_4",  # Diarrhea < 14 days
    "symptoms_adm_5",  # Diarrhea >= 14 days
    "symptoms_adm_6",  # Fever < 7 days
    "symptoms_adm_7",  # Fever >= 7 days
    "symptoms_adm_8",  # Vomiting everything
    "symptoms_adm_9",  # Abnormally sleepy
    "symptoms_adm_10", # Swelling of both feet
    "symptoms_adm_11", # Changes in urine color
    "symptoms_adm_12", # Making less urine than usual
    "symptoms_adm_13", # Blood in stool
    "symptoms_adm_14", # Seizure/convulsions
    "symptoms_adm_15"  # Coma
  )

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# Laboratory variables           ----
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ 

lab <-  c(
  "hemoglobin_gpdl_adm",
  "anemia",                 
  "malariastatuspos_adm",
  "lactate_mmolpl_adm",
  "glucose_mmolpl_adm_new",
  "hiv_status_new",
  "creatinineoutside_adm",
  "egfr_adm"                
)


# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# Discharge Characteristic      -----
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ 

discharge <-  c(

  # Discharge Status & Vitals
  "feedingstatus_dis",
  "temperature_dis",
  "spo2_dis",
  "hypoxemia_dis",    
  "concern_dis"
)

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# All Potential Predictors    -----
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

predictors <- c(
  sociodemographics,
  admission,
  clinical,
  lab,
  discharge
)

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# DATA IMPUTATION            ------
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

dat_impute <- dat_clean |> 
  select(all_of(predictors), pd_outcome)

dim(dat_impute)
length(predictors)

setdiff(predictors, colnames(dat_impute)) # Predictors dont include the outcome var
setdiff(colnames(dat_impute), predictors) 
n_distinct(predictors)

predictors[duplicated(predictors)]
predictors <- predictors[!duplicated(predictors)]

## ~~~~~~~~~~~~~~~~~~~~~
## Remove variables ####
## ~~~~~~~~~~~~~~~~~~~~~

# Identify variables with high amounts (>25%) of missing data for removal
# Use the combined derivation and validation sets for this

# High missing data
remove_var <- 
  dat_impute %>% 
  select(all_of(predictors)) %>% 
  ungroup() %>% 
  summarise_all(~sum(is.na(.))) %>% 
  reshape2::melt() %>% 
  mutate(PCMissing = value / nrow(dat_impute)) %>% 
  filter(PCMissing > 0.25)
remove_var

# Identify variables with near-zero variance in the stillbirth cohort
#  Note: the outcome probably has near-zero variance too but don't remove
nearZeroVar(dat_impute, names = TRUE)
near_zero_var <- nearZeroVar(dat_impute %>% select(-pd_outcome), names = TRUE)

# Remove variables
predictors_removed <- predictors[!(predictors %in% c(remove_var$variable, near_zero_var))]

## ~~~~~~~~~~~~~~~~~~~~~~~
## Imputation of data ####
## ~~~~~~~~~~~~~~~~~~~~~~~

dat_impute <- dat_impute %>% 
  select(pd_outcome,
         all_of(predictors_removed))

set.seed(261119)
dat_impute <- kNN(dat_impute, imp_var = FALSE)

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
#  Post DISCHARGE OUTCOMES   ------
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# 10 fold cross validation
set.seed(261119)
folds <- createFolds(dat_impute$pd_outcome, k = 10)
N <- length(folds)

# Machine learning parameters 
fitControl <- trainControl(method = "cv", # Cross-fold validation
                           number = 10,  # 10 folds
                           classProbs = TRUE, # Predicted class probabilities 
                           summaryFunction = allStats, # Summary stats
                           savePredictions = TRUE, # Save the predictions
                           allowParallel = TRUE) # Enable parallel processing

# Tuning grid for parameter search
glmnGrid <- expand.grid(alpha = seq(.1, 0.9, by = 0.2),
                        lambda = seq(0.01, 0.1, by = 0.01))

# Empty vector to store results
perf_glmnet_obstetric_cv <- data.frame(Threshold = rep(NA, N),
                                       Spec = NA,
                                       Sens = NA, 
                                       AUC = NA,
                                       PPV = NA,
                                       NPV = NA,
                                       PRAUC = NA,
                                       F1 = NA,
                                       BrierScore = NA)


## ~~~~~~~~~~~~~~~
## Nested CV  ####
## ~~~~~~~~~~~~~~~

# Number of cores for parallel processing
n_cores <- detectCores() - 1

# create the cluster for caret to use
cl <- makePSOCKcluster(n_cores)
registerDoParallel(cl)

# Begin loop for cross-validation
for (i in 1:N) {
  
  cat(paste0("Fold: ", i, "    Start Time: ", Sys.time()))
  
  # Training and test set
  train_set <- dat_impute[-folds[[i]], ]
  test_set <- dat_impute[folds[[i]], ]
  
}

# End parallel processing
stopCluster(cl)


