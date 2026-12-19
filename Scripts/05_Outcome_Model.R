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
library(broom)

# For missing data imputation
library(VIM)

# For machine learning
library(caret)
library(pROC)
library(PRROC)
library(DescTools)
library(MLmetrics)
library(performanceEstimation)
library(performance)
library(DALEX)

# For parallel processing
library(parallel)
library(doParallel)
library(tictoc)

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
  "traveldist_adm_new",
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
    "weight_for_age",   
    "height_for_age",   
    "muac_mm_adm",     
    "temp_c_adm",      
    "bmi_for_age",

    "respdistress_adm", # Severe respiratory distress
    "caprefill_adm",    # Capillary refill >= 3 seconds
    "jaundice_adm",     # Evidence of jaundice
    "pallorcojunc_adm",
    "swelling_adm",
    "bloodtransfuse_adm",
    # "urinecolor_adm",
    #"dehydration_adm",  # Dehydration signs (Note: 34.1% missingness)
    "rr_zscore_adm",   # Replace with rr_zscore_adm once computed
    "hr_zscore_adm",  # Replace with hr_zscore_adm once computed
    #"temp_c_adm",
    "spo2_adm",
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
  "urine_color_cat",
  "egfr_adm"                
)

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# Discharge Characteristic      -----
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ 

discharge <-  c(
  # Discharge Status & Vitals
  "feedingstatus_dis"
  # "temperature_dis",
  # "spo2_dis",
  # "hypoxemia_dis",
  # "hypoxia_dis",
  # "concern_dis",
  # "transfusion_dis",
  # "dischstatus_dis",
  # "rr_zscore_dis"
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

setdiff(predictors, colnames(dat_impute)) # Predictors don't include the outcome var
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

# Identify variables with near-zero variance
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

# Convert the outcome to a factor for classification
table(dat_impute$pd_outcome)
dat_impute$pd_outcome <- factor(dat_impute$pd_outcome, levels = c(0, 1), labels = c("Survived", "Died"))

# Set seed for reproducibility
set.seed(261119)
dat_impute <- kNN(dat_impute, imp_var = FALSE)


# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
#  BASELINE ADMISSION MODEL   -----
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

analysis_date <- "2026-12-07"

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
glmnGrid <- expand.grid(alpha = seq(0.1, 0.9, by = 0.2),
                        lambda = seq(0.01, 0.1, by = 0.01))

# Empty vector to store results
perf_glmnet_cv <- data.frame(Threshold = rep(NA, N),
                             Spec = NA,
                             Sens = NA, 
                             AUC = NA,
                             PPV = NA,
                             NPV = NA,
                             PRAUC = NA,
                             F1 = NA,
                             BrierScore = NA,
                             Survived = NA,
                             Died = NA)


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
  tic()
  cat(paste0("Fold: ", i, "    Start Time: ", Sys.time()))
  
  # Training and test set
  train_set <- dat_impute[-folds[[i]], ]
  test_set <- dat_impute[folds[[i]], ]
  
  # Fit model
  set.seed(261207)
  elastic_net_fold <- 
    train(pd_outcome ~ .,
          data = train_set, 
          method = "glmnet",
          tuneGrid = glmnGrid,
          preProc = c("center", "scale"), # center and scale variables 
          metric = "ROC",
          trControl = fitControl) 
  
  # Predictions
  predictions_fold <- predict(elastic_net_fold, test_set, "prob")
  
  # perf_glmnet_cv$Survived[i] <- predictions_fold$Survived
  # perf_glmnet_cv$Died[i] <- predictions_fold$Died
  perf_glmnet_cv$Survived[i] <- mean(predictions_fold$Died[test_set$pd_outcome == "Survived"])
  perf_glmnet_cv$Died[i] <- mean(predictions_fold$Died[test_set$pd_outcome == "Died"])
  
  # ROC
  roc_fold <- roc(test_set$pd_outcome, predictions_fold$Died, ci = TRUE)
  
  # Get optimal cut-offs
  coords_fold <- pROC::coords(roc_fold, "all")
  coords_fold_youden <- pROC::coords(roc_fold, "best", best.method = "youden")
  
  perf_glmnet_cv$Threshold[i] <- coords_fold_youden$threshold
  
  # Classification at optimal cut-off and true classes
  predictions_fold <- predictions_fold %>% 
    mutate(
      CutoffClasses = factor(ifelse(Died > coords_fold_youden$threshold, "Died", "Survived"),
                             levels = c("Died", "Survived")),
      TrueClasses = factor(test_set$pd_outcome, levels = c("Died", "Survived")))
  
  # Confusion matrix using optimal cut-off
  confusion_matrix_fold <- confusionMatrix(predictions_fold$CutoffClasses, 
                                           predictions_fold$TrueClasses,
                                           mode = "everything",
                                           positive = "Died")
  print(confusion_matrix_fold)
  
  # Store performance metrics
  perf_glmnet_cv$Sens[i] <- confusion_matrix_fold$byClass[1]
  perf_glmnet_cv$Spec[i] <- confusion_matrix_fold$byClass[2]
  perf_glmnet_cv$AUC[i] <- roc_fold$auc
  
  perf_glmnet_cv$PPV[i] <- confusion_matrix_fold$byClass[3]
  perf_glmnet_cv$NPV[i] <- confusion_matrix_fold$byClass[4]
  perf_glmnet_cv$F1[i] <- confusion_matrix_fold$byClass[7]
  
  # Precision, recall, and PRAUC
  pr_curve_fold <- pr.curve(predictions_fold$Died[predictions_fold$TrueClasses == "Died"],
                            predictions_fold$Died[predictions_fold$TrueClasses == "Survived"],
                            curve = TRUE)
  
  perf_glmnet_cv$PRAUC[i] <- pr_curve_fold$auc.integral
  
  # Brier score: mean((predicted_prob - actual_0_1)^2)
  perf_glmnet_cv$BrierScore[i] <- mean(
    (predictions_fold$Died - ifelse(predictions_fold$TrueClasses == "Died", 1, 0))^2
  )
  
  # Variable importance 
  if (i == 1) {
    var_imp_glmnet_cv <- data.frame(varImp(elastic_net_fold)$importance)
    var_imp_glmnet_cv <- cbind(var_imp_glmnet_cv, replicate(9, var_imp_glmnet_cv))
    colnames(var_imp_glmnet_cv) <- paste0("Fold", 1:N)
    var_imp_glmnet_cv[, 2:N] <- NA
  } else {
    var_imp_glmnet_cv[,i] <- varImp(elastic_net_fold)$importance
  }
  
  toc()
}
# End parallel processing
stopCluster(cl)


## ~~~~~~~~~~
## Average cv performance ####
## ~~~~~~~~~~

# Average performance across fold
perf_glmnet_cv <- round(perf_glmnet_cv, 3) %>% 
  rbind(round(apply(perf_glmnet_cv, 2, mean), 3))

# Add column for Fold
perf_glmnet_cv <- perf_glmnet_cv %>% 
  rownames_to_column(var = "Fold")
perf_glmnet_cv$Fold[11] <- "Average"


## ~~~~~~~~~~
## Average variable importance ####
## ~~~~~~~~~~

# Get average rank of variable importance
rank_glmnet_cv <- apply(var_imp_glmnet_cv, 2, function(X) rank(-X))
ave_rank_glmnet_cv <- apply(rank_glmnet_cv, 1, mean) %>% 
  sort() %>% 
  data.frame() %>% 
  rownames_to_column(var = "Variable") %>% 
  mutate(Variable = factor(Variable, levels = Variable))
colnames(ave_rank_glmnet_cv)[2] <- "Rank"

# How many times variable was in top 8
count_rank_glmnet_cv <- apply(rank_glmnet_cv, 1, function(X) sum(X %in% 1:8)) %>% 
  sort(decreasing = TRUE) %>% 
  data.frame() %>% 
  rownames_to_column(var = "Variable")

# Combine
ave_rank_glmnet_cv$Selected <- count_rank_glmnet_cv$.[match(ave_rank_glmnet_cv$Variable, 
                                                            count_rank_glmnet_cv$Variable)]
ave_rank_glmnet_cv %>% 
  arrange(desc(Selected)) %>% 
  slice(1:20)

write.csv(ave_rank_glmnet_cv, paste0("Results/Average rank variable importance ", analysis_date, ".csv"))
write.csv(perf_glmnet_cv, paste0("Results/fold_metrics ", analysis_date, ".csv"))


# Save the results
save(
  dat_clean,
  dat_impute,
  train_set,
  test_set,
  elastic_net_fold,
  perf_glmnet_cv,
  ave_rank_glmnet_cv,
  folds,
  file = "Workspace/sdoc_baseline_model.RData"
)

# ~~~~~~~~~~~~~~~~~~~~~~~~~
# ADMISSION MODEL     ----
# ~~~~~~~~~~~~~~~~~~~~~~~~~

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
glmnGrid <- expand.grid(alpha = seq(0.1, 0.9, by = 0.2),
                        lambda = seq(0.01, 0.1, by = 0.01))

# Empty vector to store results
perf_glmnet_cv <- data.frame(Threshold = rep(NA, N),
                             Spec = NA,
                             Sens = NA, 
                             AUC = NA,
                             PPV = NA,
                             NPV = NA,
                             PRAUC = NA,
                             F1 = NA,
                             BrierScore = NA,
                             Survived = NA,
                             Died = NA
                             )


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
  
  # Fit model
  set.seed(261207)
  elastic_net_fold <- 
    train(pd_outcome ~ .,
          data = train_set |> 
            select(pd_outcome,
                   predictors),
          method = "glmnet",
          tuneGrid = glmnGrid,
          preProc = c("center", "scale"), # center and scale variables 
          metric = "ROC",
          trControl = fitControl) 
  
  # Predictions
  predictions_fold <- predict(elastic_net_fold, test_set, "prob")
  
  perf_glmnet_cv$Survived[i] <- mean(predictions_fold$Died[test_set$pd_outcome == "Survived"])
  perf_glmnet_cv$Died[i] <- mean(predictions_fold$Died[test_set$pd_outcome == "Died"])
  
  # ROC
  roc_fold <- roc(test_set$pd_outcome, predictions_fold$Died, ci = TRUE)
  
  # Get optimal cut-offs
  coords_fold <- pROC::coords(roc_fold, "all")
  coords_fold_youden <- pROC::coords(roc_fold, "best", best.method = "youden")
  
  perf_glmnet_cv$Threshold[i] <- coords_fold_youden$threshold
  
  # Classification at optimal cut-off and true classes
  predictions_fold <- predictions_fold %>% 
    mutate(
      CutoffClasses = factor(ifelse(Died > coords_fold_youden$threshold, "Died", "Survived"),
      levels = c("Died", "Survived")),
      TrueClasses = factor(test_set$pd_outcome, levels = c("Died", "Survived")))
  
  # Confusion matrix using optimal cut-off
  confusion_matrix_fold <- confusionMatrix(predictions_fold$CutoffClasses, 
                                           predictions_fold$TrueClasses,
                                           mode = "everything",
                                           positive = "Died")
  print(confusion_matrix_fold)
  
  # Store performance metrics
  perf_glmnet_cv$Sens[i] <- confusion_matrix_fold$byClass[1]
  perf_glmnet_cv$Spec[i] <- confusion_matrix_fold$byClass[2]
  perf_glmnet_cv$AUC[i] <- roc_fold$auc
  
  perf_glmnet_cv$PPV[i] <- confusion_matrix_fold$byClass[3]
  perf_glmnet_cv$NPV[i] <- confusion_matrix_fold$byClass[4]
  perf_glmnet_cv$F1[i] <- confusion_matrix_fold$byClass[7]
  
  # Precision, recall, and PRAUC
  pr_curve_fold <- pr.curve(predictions_fold$Died[predictions_fold$TrueClasses == "Died"],
                            predictions_fold$Died[predictions_fold$TrueClasses == "Survived"],
                            curve = TRUE)
  
  perf_glmnet_cv$PRAUC[i] <- pr_curve_fold$auc.integral
  
  # Brier score: mean((predicted_prob - actual_0_1)^2)
  perf_glmnet_cv$BrierScore[i] <- mean(
    (predictions_fold$Died - ifelse(predictions_fold$TrueClasses == "Died", 1, 0))^2
  )
  
  # Variable importance 
  # if (i == 1) {
  #   var_imp_glmnet_cv <- data.frame(varImp(elastic_net_fold)$importance)
  #   var_imp_glmnet_cv <- cbind(var_imp_glmnet_cv, replicate(9, var_imp_glmnet_cv))
  #   colnames(var_imp_glmnet_cv) <- paste0("Fold", 1:N)
  #   var_imp_glmnet_cv[, 2:N] <- NA
  # } else {
  #   var_imp_glmnet_cv[,i] <- varImp(elastic_net_fold)$importance
  # }
  
  # Create the explainer using test_set
  y_test <- ifelse(test_set$pd_outcome == "Died", 1, 0)
  model_explainer <- DALEX::explain(
    model = elastic_net_fold,
    data  = test_set[, names(test_set) != "pd_outcome"], # predictors only
    y     = y_test,
    predict_function = function(m, newdata) {
      as.numeric(predict(m, newdata, type = "prob")[, "Died"])
    },
    verbose = FALSE
  )
  
  set.seed(261211)
  model_importance_fold  <- model_parts(explainer = model_explainer)
  model_importance_fold <- data.frame(model_importance_fold)
  model_importance_fold <- model_importance_fold %>%
    group_by(variable) %>%
    summarise(importance = mean(dropout_loss)) %>%
    data.frame()
  
  # Variable importance
  if (i == 1) {
    model_importance_cv <- cbind(model_importance_fold,
                                 replicate(9, model_importance_fold[,2]))
    colnames(model_importance_cv) <- c("variable", paste0("Fold", 1:N))
  } else {
    model_importance_cv[, i+1] <- model_importance_fold$importance
  }
  
}


# End parallel processing
stopCluster(cl)


## ~~~~~~~~~~
## Average cv performance ####
## ~~~~~~~~~~

# Average performance across fold
perf_glmnet_cv <- round(perf_glmnet_cv, 3) %>% 
  rbind(round(apply(perf_glmnet_cv, 2, mean), 3))

# Add column for Fold
perf_glmnet_cv <- perf_glmnet_cv %>% 
  rownames_to_column(var = "Fold")
perf_glmnet_cv$Fold[11] <- "Average"


## ~~~~~~~~~~
## Average variable importance ####
## ~~~~~~~~~~

# Get average rank of variable importance
rank_glmnet_cv <- apply(Filter(is.numeric, model_importance_cv), 2, function(X) rank(-X))
rownames(rank_glmnet_cv) <- model_importance_cv$variable

ave_rank_glmnet_cv <- apply(rank_glmnet_cv, 1, mean) %>% 
  sort() %>% 
  data.frame() %>% 
  rownames_to_column(var = "Variable") %>% 
  mutate(Variable = factor(Variable, levels = Variable))
colnames(ave_rank_glmnet_cv)[2] <- "Rank"

# How many times variable was in top 8
count_rank_glmnet_cv <- apply(rank_glmnet_cv, 1, function(X) sum(X %in% 1:8)) %>% 
  sort(decreasing = TRUE) %>% 
  data.frame() %>% 
  rownames_to_column(var = "Variable")

# Combine
ave_rank_glmnet_cv$Selected <- count_rank_glmnet_cv$.[match(ave_rank_glmnet_cv$Variable, 
                                                            count_rank_glmnet_cv$Variable)]

ave_rank_glmnet_cv %>% 
  arrange(desc(Selected)) %>% 
  slice(1:20)

write.csv(ave_rank_glmnet_cv, paste0("Results/Model Results/Admission model variable importance ", Sys.Date(), ".csv"))
write.csv(perf_glmnet_cv, paste0("Results/Model Results/Admission fold_metrics ", Sys.Date(), ".csv"))

# Save the results
save(
  dat_clean,
  dat_impute,
  train_set,
  test_set,
  elastic_net_fold,
  perf_glmnet_cv,
  ave_rank_glmnet_cv,
  folds,
  file = "Workspace/sdoc_baseline_admission_model.RData"
)


# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# REDUCED MODEL               -----
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# Use the 8 top variables from baseline model
reduced_vars <- c("malariastatuspos_adm",
                  "swelling_adm",
                  "priorhealth_adm",
                  "comorbidity_adm_5",
                  "rr_zscore_adm",
                  "jaundice_adm",
                  "traveldist_adm_new",
                  "respdistress_adm")

# 10 fold cross validation
set.seed(261211)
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
glmnGrid <- expand.grid(alpha = seq(0.1, 0.9, by = 0.2),
                        lambda = seq(0.01, 0.1, by = 0.01))

# Empty vector to store results
perf_glmnet_reduced_cv <- data.frame(Threshold = rep(NA, N),
                                     Spec = NA,
                                     Sens = NA, 
                                     AUC = NA,
                                     PPV = NA,
                                     NPV = NA,
                                     PRAUC = NA,
                                     F1 = NA,
                                     BrierScore = NA,
                                     Survive = NA,
                                     Died = NA)

# Empty list for storing output of each fold
roc_glmnet_reduced_cv <- rep(list(NA), N)
pr_glmnet_reduced_cv <- rep(list(NA), N)
predictions_glmnet_reduced_cv <- rep(list(NA), N)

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
  tic()
  cat(paste0("Fold: ", i, "    Start Time: ", Sys.time()))
  
  # Training and test set
  train_set <- dat_impute[-folds[[i]], ]
  test_set <- dat_impute[folds[[i]], ]
  
  # Fit model
  set.seed(261207)
  elastic_net_fold_reduced <- 
    train(pd_outcome ~ .,
          data = train_set[, c("pd_outcome", reduced_vars)],
          method = "glmnet",
          tuneGrid = glmnGrid,
          preProc = c("center", "scale"), # center and scale variables 
          metric = "ROC",
          trControl = fitControl) 
  
  # Predictions
  predictions_fold <- predict(elastic_net_fold_reduced, test_set, "prob")
  
  perf_glmnet_reduced_cv$Survived[i] <- mean(predictions_fold$Died[test_set$pd_outcome == "Survived"])
  perf_glmnet_reduced_cv$Died[i] <- mean(predictions_fold$Died[test_set$pd_outcome == "Died"])
  
  # ROC
  roc_fold <- roc(test_set$pd_outcome, predictions_fold$Died, ci = TRUE)
  roc_glmnet_reduced_cv[[i]] <- roc_fold
  
  # Get optimal cut-offs
  coords_fold <- pROC::coords(roc_fold, "all")
  coords_fold_youden <- pROC::coords(roc_fold, "best", best.method = "youden")
  
  perf_glmnet_reduced_cv$Threshold[i] <- coords_fold_youden$threshold

  # Classification at optimal cut-off and true classes
  predictions_fold <- predictions_fold %>% 
    mutate(
      CutoffClasses = factor(ifelse(Died > coords_fold_youden$threshold, "Died", "Survived"),
                             levels = c("Died", "Survived")),
      TrueClasses = factor(test_set$pd_outcome, levels = c("Died", "Survived")))
  predictions_glmnet_reduced_cv[[i]] <- predictions_fold
  
  # Confusion matrix using optimal cut-off
  confusion_matrix_fold <- confusionMatrix(predictions_fold$CutoffClasses, 
                                           predictions_fold$TrueClasses,
                                           mode = "everything",
                                           positive = "Died")
  print(confusion_matrix_fold)
  
  # Store performance metrics
  perf_glmnet_reduced_cv$Sens[i] <- confusion_matrix_fold$byClass[1]
  perf_glmnet_reduced_cv$Spec[i] <- confusion_matrix_fold$byClass[2]
  perf_glmnet_reduced_cv$AUC[i] <- roc_fold$auc
  
  perf_glmnet_reduced_cv$PPV[i] <- confusion_matrix_fold$byClass[3]
  perf_glmnet_reduced_cv$NPV[i] <- confusion_matrix_fold$byClass[4]
  perf_glmnet_reduced_cv$F1[i] <- confusion_matrix_fold$byClass[7]
  
  # Precision, recall, and PRAUC
  pr_curve_fold <- pr.curve(predictions_fold$Died[predictions_fold$TrueClasses == "Died"],
                            predictions_fold$Died[predictions_fold$TrueClasses == "Survived"],
                            curve = TRUE)
  pr_glmnet_reduced_cv[[i]] <- pr_curve_fold
  
  perf_glmnet_reduced_cv$PRAUC[i] <- pr_curve_fold$auc.integral
  
  # Brier score: mean((predicted_prob - actual_0_1)^2)
  perf_glmnet_reduced_cv$BrierScore[i] <- mean(
    (predictions_fold$Died - ifelse(predictions_fold$TrueClasses == "Died", 1, 0))^2
  )
  
  # Create the explainer using test_set
  y_test <- ifelse(test_set$pd_outcome == "Died", 1, 0)
  model_explainer <- DALEX::explain(
    model = elastic_net_fold_reduced,
    data  = test_set[, reduced_vars],
    y     = y_test,
    predict_function = function(m, newdata) predict(m, newdata, type = "prob")[, "Died"], 
    verbose = FALSE
  )
  
  set.seed(261211)
  model_importance_fold  <- model_parts(explainer = model_explainer)
  model_importance_fold <- data.frame(model_importance_fold)
  model_importance_fold <- model_importance_fold %>%
    group_by(variable) %>%
    summarise(importance = mean(dropout_loss)) %>%
    data.frame()
  
  # Variable importance
  # if (i == 1) {
  #   model_importance_cv <- cbind(model_importance_fold,
  #                                replicate(9, model_importance_fold[,2]))
  #   colnames(model_importance_cv) <- c("variable", paste0("Fold", 1:N))
  # } else {
  #   model_importance_cv[, i+1] <- model_importance_fold$importance
  # }
  
  # Variable importance aligned by variable name across folds
  if (i == 1) {
    model_importance_cv <- data.frame(variable = model_importance_fold$variable)
  }
  model_importance_cv[[paste0("Fold", i)]] <- model_importance_fold$importance[
    match(model_importance_cv$variable, model_importance_fold$variable)
  ]
  
  toc()
}

# End parallel processing
stopCluster(cl)


## ~~~~~~~~~~
## Average cv performance ####
## ~~~~~~~~~~

# Average performance across fold
perf_glmnet_reduced_cv <- round(perf_glmnet_reduced_cv, 3) %>% 
  rbind(round(apply(perf_glmnet_reduced_cv, 2, mean), 3))

# Add column for Fold
perf_glmnet_reduced_cv <- perf_glmnet_reduced_cv %>% 
  rownames_to_column(var = "Fold")
perf_glmnet_reduced_cv$Fold[11] <- "Average"


## ~~~~~~~~~~
## Average variable importance ####
## ~~~~~~~~~~

# Get average rank of variable importance
rank_glmnet_reduced_cv <- apply(Filter(is.numeric, model_importance_cv), 2, function(X) rank(-X))
rownames(rank_glmnet_reduced_cv) <- model_importance_cv$variable

ave_rank_glmnet_reduced_cv <- apply(rank_glmnet_reduced_cv, 1, mean) %>% 
  sort() %>% 
  data.frame() %>% 
  rownames_to_column(var = "Variable") %>% 
  mutate(Variable = factor(Variable, levels = Variable))
colnames(ave_rank_glmnet_reduced_cv)[2] <- "Rank"

# How many times variable was in top 8
count_rank_glmnet_reduced_cv <- apply(rank_glmnet_reduced_cv, 1, function(X) sum(X %in% 1:8)) %>% 
  sort(decreasing = TRUE) %>% 
  data.frame() %>% 
  rownames_to_column(var = "Variable")

# Combine
ave_rank_glmnet_reduced_cv$Selected <- count_rank_glmnet_reduced_cv$.[match(ave_rank_glmnet_reduced_cv$Variable, 
                                                                            count_rank_glmnet_reduced_cv$Variable)]

ave_rank_glmnet_reduced_cv %>% 
  arrange(desc(Selected)) %>% 
  slice(1:20)

write.csv(ave_rank_glmnet_reduced_cv, paste0("Results/Average rank variable importance ", Sys.Date(), ".csv"))
write.csv(perf_glmnet_reduced_cv, paste0("Results/Reduced_model_metrics ", Sys.Date(), ".csv"))

# Save
save(
  dat_clean,
  dat_impute,
  train_set,
  test_set,
  elastic_net_fold_reduced,
  perf_glmnet_reduced_cv,
  ave_rank_glmnet_reduced_cv,
  folds,
  file = "Workspace/sdoc_reduced_model.RData"
)

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# REDUCED MODEL + FEEDING STATUS AT DISCHARGE  -----
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# Use the 8 top variables from baseline model
reduced_vars <- c("malariastatuspos_adm",
                  "swelling_adm",
                  "priorhealth_adm",
                  "comorbidity_adm_5",
                  "rr_zscore_adm",
                  "jaundice_adm",
                  "traveldist_adm_new",
                  "respdistress_adm")

discharge <-  c("feedingstatus_dis")

# Combine all intended predictors
selected_vars <- c(reduced_vars, discharge)


# 10 fold cross validation
set.seed(261211)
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
glmnGrid <- expand.grid(alpha = seq(0.1, 0.9, by = 0.2),
                        lambda = seq(0.01, 0.1, by = 0.01))

# Empty vector to store results
perf_glmnet_increased_cv <- data.frame(Threshold = rep(NA, N),
                                       Spec = NA,
                                       Sens = NA, 
                                       AUC = NA,
                                       PPV = NA,
                                       NPV = NA,
                                       PRAUC = NA,
                                       F1 = NA,
                                       BrierScore = NA)

# Empty list for storing output of each fold
roc_glmnet_reduced_cv <- rep(list(NA), N)
pr_glmnet_reduced_cv <- rep(list(NA), N)
predictions_glmnet_reduced_cv <- rep(list(NA), N)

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
  tic()
  cat(paste0("Fold: ", i, "    Start Time: ", Sys.time()))
  
  # Training and test set
  train_set <- dat_impute[-folds[[i]], ]
  test_set <- dat_impute[folds[[i]], ]
  
  # Fit model
  set.seed(261207)
  elastic_net_fold_increased <- 
    train(pd_outcome ~ .,
          data = train_set[, c("pd_outcome", selected_vars)],
          method = "glmnet",
          tuneGrid = glmnGrid,
          preProc = c("center", "scale"), # center and scale variables 
          metric = "ROC",
          trControl = fitControl) 
  
  # Predictions
  predictions_fold <- predict(elastic_net_fold_increased, test_set, "prob")
  
  # ROC
  roc_fold <- roc(test_set$pd_outcome, predictions_fold$Died, ci = TRUE)
  roc_glmnet_reduced_cv[[i]] <- roc_fold
  
  # Get optimal cut-offs
  coords_fold <- pROC::coords(roc_fold, "all")
  coords_fold_youden <- pROC::coords(roc_fold, "best", best.method = "youden")
  
  perf_glmnet_increased_cv$Threshold[i] <- coords_fold_youden$threshold
  
  # Classification at optimal cut-off and true classes
  predictions_fold <- predictions_fold %>% 
    mutate(
      CutoffClasses = factor(ifelse(Died > coords_fold_youden$threshold, "Died", "Survived"),
                             levels = c("Died", "Survived")),
      TrueClasses = factor(test_set$pd_outcome, levels = c("Died", "Survived")))
  predictions_glmnet_reduced_cv[[i]] <- predictions_fold
  
  # Confusion matrix using optimal cut-off
  confusion_matrix_fold <- confusionMatrix(predictions_fold$CutoffClasses, 
                                           predictions_fold$TrueClasses,
                                           mode = "everything",
                                           positive = "Died")
  print(confusion_matrix_fold)
  
  # Store performance metrics
  perf_glmnet_increased_cv$Sens[i] <- confusion_matrix_fold$byClass[1]
  perf_glmnet_increased_cv$Spec[i] <- confusion_matrix_fold$byClass[2]
  perf_glmnet_increased_cv$AUC[i] <- roc_fold$auc
  
  perf_glmnet_increased_cv$PPV[i] <- confusion_matrix_fold$byClass[3]
  perf_glmnet_increased_cv$NPV[i] <- confusion_matrix_fold$byClass[4]
  perf_glmnet_increased_cv$F1[i] <- confusion_matrix_fold$byClass[7]
  
  # Precision, recall, and PRAUC
  pr_curve_fold <- pr.curve(predictions_fold$Died[predictions_fold$TrueClasses == "Died"],
                            predictions_fold$Died[predictions_fold$TrueClasses == "Survived"],
                            curve = TRUE)
  pr_glmnet_reduced_cv[[i]] <- pr_curve_fold
  
  perf_glmnet_increased_cv$PRAUC[i] <- pr_curve_fold$auc.integral
  
  # Brier score: mean((predicted_prob - actual_0_1)^2)
  perf_glmnet_increased_cv$BrierScore[i] <- mean(
    (predictions_fold$Died - ifelse(predictions_fold$TrueClasses == "Died", 1, 0))^2
  )
  
  # Create the explainer using test_set
  y_test <- ifelse(test_set$pd_outcome == "Died", 1, 0)
  model_explainer <- DALEX::explain(
    model = elastic_net_fold_increased,
    data  = test_set[, c(reduced_vars, discharge)],
    y     = y_test,
    predict_function = function(m, newdata) predict(m, newdata, type = "prob")[, "Died"], 
    verbose = FALSE
  )
  
  set.seed(261211)
  model_importance_fold  <- model_parts(explainer = model_explainer)
  model_importance_fold <- data.frame(model_importance_fold)
  model_importance_fold <- model_importance_fold %>%
    group_by(variable) %>%
    summarise(importance = mean(dropout_loss)) %>%
    data.frame()
  
  # Variable importance
  # if (i == 1) {
  #   model_importance_cv <- cbind(model_importance_fold,
  #                                replicate(9, model_importance_fold[,2]))
  #   colnames(model_importance_cv) <- c("variable", paste0("Fold", 1:N))
  # } else {
  #   model_importance_cv[, i+1] <- model_importance_fold$importance
  # }
  
  # Variable importance aligned by variable name across folds
  if (i == 1) {
    model_importance_cv <- data.frame(variable = model_importance_fold$variable)
  }
  model_importance_cv[[paste0("Fold", i)]] <- model_importance_fold$importance[
    match(model_importance_cv$variable, model_importance_fold$variable)
  ]
  
  toc()
}

# End parallel processing
stopCluster(cl)


## ~~~~~~~~~~
## Average cv performance ####
## ~~~~~~~~~~

# Average performance across fold
perf_glmnet_increased_cv <- round(perf_glmnet_increased_cv, 3) %>% 
  rbind(round(apply(perf_glmnet_increased_cv, 2, mean), 3))

# Add column for Fold
perf_glmnet_increased_cv <- perf_glmnet_increased_cv %>% 
  rownames_to_column(var = "Fold")
perf_glmnet_increased_cv$Fold[11] <- "Average"


## ~~~~~~~~~~
## Average variable importance ####
## ~~~~~~~~~~

# Get average rank of variable importance
rank_glmnet_increased_cv <- apply(Filter(is.numeric, model_importance_cv), 2, function(X) rank(-X))
rownames(rank_glmnet_increased_cv) <- model_importance_cv$variable

ave_rank_glmnet_increased_cv <- apply(rank_glmnet_increased_cv, 1, mean) %>% 
  sort() %>% 
  data.frame() %>% 
  rownames_to_column(var = "Variable") %>% 
  mutate(Variable = factor(Variable, levels = Variable))
colnames(ave_rank_glmnet_increased_cv)[2] <- "Rank"

# How many times variable was in top 8
count_rank_glmnet_increased_cv <- apply(rank_glmnet_increased_cv, 1, function(X) sum(X %in% 1:8)) %>% 
  sort(decreasing = TRUE) %>% 
  data.frame() %>% 
  rownames_to_column(var = "Variable")

# Combine
ave_rank_glmnet_increased_cv$Selected <- count_rank_glmnet_increased_cv$.[match(ave_rank_glmnet_increased_cv$Variable, 
                                                                                count_rank_glmnet_increased_cv$Variable)]

ave_rank_glmnet_increased_cv |> 
  filter(!Variable %in% c("_baseline_", "_full_model_")) |> 
  arrange(desc(Selected)) |>  
  slice(1:20)

write.csv(ave_rank_glmnet_increased_cv, paste0("Results/Model Results/Average rank variable importance discharge model ", Sys.Date(), ".csv"))
write.csv(perf_glmnet_increased_cv, paste0("Results/Model Results/Increased_model_metrics ", Sys.Date(), ".csv"))

# Save
save(
  dat_clean,
  dat_impute,
  train_set,
  test_set,
  elastic_net_fold_increased,
  perf_glmnet_increased_cv,
  ave_rank_glmnet_increased_cv,
  folds,
  file = "Workspace/sdoc_increased_model.RData"
)

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# REDUCED COEFFICIENT MODEL    #####
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# Machine learning parameters 
fitControl <- trainControl(method = "cv", # Cross-fold validation
                           number = 10,  # 10 folds
                           classProbs = TRUE, # Predicted class probabilities 
                           summaryFunction = allStats, # Summary stats
                           savePredictions = TRUE, # Save the predictions
                           allowParallel = TRUE) # Enable parallel processing

# Tuning grid for parameter search
glmnGrid <- expand.grid(alpha = seq(0.1, 0.9, by = 0.2),
                        lambda = seq(0.01, 0.1, by = 0.01))

# Number of cores for parallel processing
n_cores <- detectCores() - 1

# create the cluster for caret to use
cl <- makePSOCKcluster(n_cores)
registerDoParallel(cl)

# Fit model
set.seed(261217)
final_elastic_net <- 
  train(pd_outcome ~ .,
        data = dat_impute[, c("pd_outcome", reduced_vars)],
        method = "glmnet",
        tuneGrid = glmnGrid,
        preProc = c("center", "scale"), # center and scale variables 
        metric = "ROC",
        trControl = fitControl) 

# End parallel processing
stopCluster(cl)

# Performance
getTrainPerf(final_elastic_net)
final_elastic_net$resample

# Find best tuning
final_elastic_net$bestTune 

## ~~~~~~~~~~~~~~~~~
## Coefficients ####
## ~~~~~~~~~~~~~~~~~
# Model coefficients

# Extract coefficients at the optimal lambda
coef_matrix <- coef(final_elastic_net$finalModel, s = final_elastic_net$bestTune$lambda)

# # Convert to a clean data frame
# coef_reduced <- as.data.frame(as.matrix(coef_matrix))
# colnames(coef_reduced) <- "estimate"
# coef_reduced$term <- rownames(coef_reduced)
# rownames(coef_reduced) <- NULL
# 
# # Reorder columns and keep only non-zero coefficients
# coef_reduced <- coef_reduced[coef_reduced$estimate != 0, c("term", "estimate")]

# Save best model coefficients 
coef_reduced <- data.frame(
  Variable   = rownames(coef_matrix),
  Log_Odds   = round(as.numeric(coef_matrix), 4),
  Odds_Ratio = round(exp(as.numeric(coef_matrix)), 3),
  row.names  = NULL
) |> 
  filter(Log_odds != 0)

# Export coefficients ----
write.xlsx(coef_reduced, paste0("Results/Model Results/Coefficients Reduced2 (", Sys.Date(), ").xlsx"),
           colWidths = "auto", rowNames = TRUE)


# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# FINAL ADMISSION MODEL             ----
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# This includes the best discharge variable(Feeding status)

# 10 fold cross validation
set.seed(261217)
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
glmnGrid <- expand.grid(alpha = seq(0.1, 0.9, by = 0.2),
                        lambda = seq(0.01, 0.1, by = 0.01))

# Empty vector to store results
perf_glmnet_cv2 <- data.frame(Threshold = rep(NA, N),
                              Spec = NA,
                              Sens = NA, 
                              AUC = NA,
                              PPV = NA,
                              NPV = NA,
                              PRAUC = NA,
                              F1 = NA,
                              BrierScore = NA,
                              Survived = NA,
                              Died = NA
)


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
  
  # Fit model
  set.seed(261207)
  elastic_net_fold <- 
    train(pd_outcome ~ .,
          data = train_set,
          method = "glmnet",
          tuneGrid = glmnGrid,
          preProc = c("center", "scale"), # center and scale variables 
          metric = "ROC",
          trControl = fitControl) 
  
  # Predictions
  predictions_fold <- predict(elastic_net_fold, test_set, "prob")
  
  perf_glmnet_cv2$Survived[i] <- mean(predictions_fold$Died[test_set$pd_outcome == "Survived"])
  perf_glmnet_cv2$Died[i] <- mean(predictions_fold$Died[test_set$pd_outcome == "Died"])
  
  # ROC
  roc_fold <- roc(test_set$pd_outcome, predictions_fold$Died, ci = TRUE)
  
  # Get optimal cut-offs
  coords_fold <- pROC::coords(roc_fold, "all")
  coords_fold_youden <- pROC::coords(roc_fold, "best", best.method = "youden")
  
  perf_glmnet_cv2$Threshold[i] <- coords_fold_youden$threshold
  
  # Classification at optimal cut-off and true classes
  predictions_fold <- predictions_fold %>% 
    mutate(
      CutoffClasses = factor(ifelse(Died > coords_fold_youden$threshold, "Died", "Survived"),
                             levels = c("Died", "Survived")),
      TrueClasses = factor(test_set$pd_outcome, levels = c("Died", "Survived")))
  
  # Confusion matrix using optimal cut-off
  confusion_matrix_fold <- confusionMatrix(predictions_fold$CutoffClasses, 
                                           predictions_fold$TrueClasses,
                                           mode = "everything",
                                           positive = "Died")
  print(confusion_matrix_fold)
  
  # Store performance metrics
  perf_glmnet_cv2$Sens[i] <- confusion_matrix_fold$byClass[1]
  perf_glmnet_cv2$Spec[i] <- confusion_matrix_fold$byClass[2]
  perf_glmnet_cv2$AUC[i] <- roc_fold$auc
  
  perf_glmnet_cv2$PPV[i] <- confusion_matrix_fold$byClass[3]
  perf_glmnet_cv2$NPV[i] <- confusion_matrix_fold$byClass[4]
  perf_glmnet_cv2$F1[i] <- confusion_matrix_fold$byClass[7]
  
  # Precision, recall, and PRAUC
  pr_curve_fold <- pr.curve(predictions_fold$Died[predictions_fold$TrueClasses == "Died"],
                            predictions_fold$Died[predictions_fold$TrueClasses == "Survived"],
                            curve = TRUE)
  
  perf_glmnet_cv2$PRAUC[i] <- pr_curve_fold$auc.integral
  
  # Brier score: mean((predicted_prob - actual_0_1)^2)
  perf_glmnet_cv2$BrierScore[i] <- mean(
    (predictions_fold$Died - ifelse(predictions_fold$TrueClasses == "Died", 1, 0))^2
  )
  
  # Variable importance 
  # if (i == 1) {
  #   var_imp_glmnet_cv <- data.frame(varImp(elastic_net_fold)$importance)
  #   var_imp_glmnet_cv <- cbind(var_imp_glmnet_cv, replicate(9, var_imp_glmnet_cv))
  #   colnames(var_imp_glmnet_cv) <- paste0("Fold", 1:N)
  #   var_imp_glmnet_cv[, 2:N] <- NA
  # } else {
  #   var_imp_glmnet_cv[,i] <- varImp(elastic_net_fold)$importance
  # }
  
  # Create the explainer using test_set
  y_test <- ifelse(test_set$pd_outcome == "Died", 1, 0)
  model_explainer <- DALEX::explain(
    model = elastic_net_fold,
    data  = test_set[, names(test_set) != "pd_outcome"], # predictors only
    y     = y_test,
    predict_function = function(m, newdata) {
      as.numeric(predict(m, newdata, type = "prob")[, "Died"])
    },
    verbose = FALSE
  )
  
  set.seed(261211)
  model_importance_fold  <- model_parts(explainer = model_explainer)
  model_importance_fold <- data.frame(model_importance_fold)
  model_importance_fold <- model_importance_fold %>%
    group_by(variable) %>%
    summarise(importance = mean(dropout_loss)) %>%
    data.frame()
  
  # Variable importance
  if (i == 1) {
    model_importance_cv <- cbind(model_importance_fold,
                                 replicate(9, model_importance_fold[,2]))
    colnames(model_importance_cv) <- c("variable", paste0("Fold", 1:N))
  } else {
    model_importance_cv[, i+1] <- model_importance_fold$importance
  }
  
}


# End parallel processing
stopCluster(cl)


## ~~~~~~~~~~
## Average cv performance ####
## ~~~~~~~~~~

# Average performance across fold
perf_glmnet_cv2 <- round(perf_glmnet_cv2, 3) %>% 
  rbind(round(apply(perf_glmnet_cv2, 2, mean), 3))

# Add column for Fold
perf_glmnet_cv2 <- perf_glmnet_cv2 %>% 
  rownames_to_column(var = "Fold")
perf_glmnet_cv2$Fold[11] <- "Average"


## ~~~~~~~~~~
## Average variable importance ####
## ~~~~~~~~~~

# Get average rank of variable importance
rank_glmnet_cv2 <- apply(Filter(is.numeric, model_importance_cv), 2, function(X) rank(-X))
rownames(rank_glmnet_cv2) <- model_importance_cv$variable

ave_rank_glmnet_cv2 <- apply(rank_glmnet_cv2, 1, mean) %>% 
  sort() %>% 
  data.frame() %>% 
  rownames_to_column(var = "Variable") %>% 
  mutate(Variable = factor(Variable, levels = Variable))
colnames(ave_rank_glmnet_cv2)[2] <- "Rank"

# How many times variable was in top 8
count_rank_glmnet_cv2 <- apply(rank_glmnet_cv2, 1, function(X) sum(X %in% 1:8)) %>% 
  sort(decreasing = TRUE) %>% 
  data.frame() %>% 
  rownames_to_column(var = "Variable")

# Combine
ave_rank_glmnet_cv2$Selected <- count_rank_glmnet_cv2$.[match(ave_rank_glmnet_cv2$Variable, 
                                                              count_rank_glmnet_cv2$Variable)]

ave_rank_glmnet_cv2 |> 
  filter(!Variable %in% c("_baseline_", "_full_model_")) |> 
  arrange(desc(Selected)) |> 
  slice(1:20)

write.csv(ave_rank_glmnet_cv2, paste0("Results/Model Results/Final admission Ave rank importance with 10folds ", Sys.Date(), ".csv"))
write.csv(perf_glmnet_cv2, paste0("Results/Model Results/Final admission 10fold_metrics ", Sys.Date(), ".csv"))

# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
# FINAL COEFFICIENT MODEL      #####
# ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~

# Machine learning parameters 
fitControl <- trainControl(method = "cv", # Cross-fold validation
                           number = 10,  # 10 folds
                           classProbs = TRUE, # Predicted class probabilities 
                           summaryFunction = allStats, # Summary stats
                           savePredictions = TRUE, # Save the predictions
                           allowParallel = TRUE) # Enable parallel processing

# Tuning grid for parameter search
glmnGrid <- expand.grid(alpha = seq(0.1, 0.9, by = 0.2),
                        lambda = seq(0.01, 0.1, by = 0.01))

# Number of cores for parallel processing
n_cores <- detectCores() - 1

# create the cluster for caret to use
cl <- makePSOCKcluster(n_cores)
registerDoParallel(cl)

# Fit model
set.seed(261217)
final_elastic_net2 <- 
  train(pd_outcome ~ .,
        data = dat_impute[, c("pd_outcome", reduced_vars, discharge)],
        method = "glmnet",
        tuneGrid = glmnGrid,
        preProc = c("center", "scale"), # center and scale variables 
        metric = "ROC",
        trControl = fitControl) 

# End parallel processing
stopCluster(cl)

# Performance
getTrainPerf(final_elastic_net2)
final_elastic_net2$resample

# Find best tuning
final_elastic_net2$bestTune 

# Mean and standard deviation
final_elastic_net2$preProcess$mean
final_elastic_net2$preProcess$std


## ~~~~~~~~~~~~~~~~~
## Coefficients ####
## ~~~~~~~~~~~~~~~~~
# Model coefficients

# Extract coefficients at the optimal lambda
coef_matrix <- coef(final_elastic_net2$finalModel, s = final_elastic_net2$bestTune$lambda)

# Save best model coefficients 
coef_reduced <- data.frame(
  Variable   = rownames(coef_matrix),
  Log_Odds   = round(as.numeric(coef_matrix), 4),
  row.names  = NULL) |>
  mutate(
    Mean = unname(round(final_elastic_net2$preProcess$mean[Variable], 4)),
    SD = unname(round(final_elastic_net2$preProcess$std[Variable], 4))) |> 
  filter(Log_Odds != 0)

# coef_export <- data.frame(lapply(coef_reduced, unname))

# Export coefficients ----
write.xlsx(coef_reduced, paste0("Results/Model Results/Coefficients Reduced + discharge2 feeding (", Sys.Date(), ").xlsx"),
           colWidths = "auto", rowNames = TRUE)



