#!/usr/bin/env Rscript
# Score-free training only. Each fold and repeat starts in a fresh R process.
source("scripts/club_revised_calibration.R", local=TRUE)
revised_checkpoint <- "outputs/club_model/production/checkpoints/revised-2026-12-22"
revised_read <- function(name) forward_read(file.path(revised_root,name))

revised_authority <- function() {
  forward_require_review()
  manifest <- file.path(revised_root,"review_manifest.csv")
  receipt <- file.path(revised_root,"owner_review.json")
  review <- jsonlite::read_json(receipt)
  files <- forward_read(manifest)
  stopifnot(club_review_sha(receipt)=="244e4e97475b26786dd4daf4d03256561bc0d39ffbe1108a0e07f75d5efec6dd",
    identical(review$decision,"approved"),identical(review$release_authorized,FALSE),
    identical(review$review_manifest_sha256,club_review_sha(manifest)),
    review$review_manifest_sha256=="80a9ee649c8e46f56205e70ed71882ab2ac8f8e9cc913f3f2b5329e4b8644967",
    nrow(files)==64L,!anyDuplicated(files$artifact_path),
    all(file.size(files$artifact_path)==as.numeric(files$bytes)),
    all(vapply(files$artifact_path,club_review_sha,"")==files$sha256))
  list(runner=club_review_sha("scripts/fit_club_revised.R"),
       engine=phase19_production_code_identity(),inventory=review$review_manifest_sha256,
       review=club_review_sha(receipt))
}

revised_roles <- function() {
  revised_authority()
  stopifnot(system2("python3",c("-B","scripts/verify_club_revised_folds.py"))==0L)
  registry <- revised_read("fold_registry.csv")
  roles <- revised_read("role_inventory.csv.gz")
  folds <- revised_inventory()
  stopifnot(identical(names(folds),registry$fold_id),length(folds)==8L,nrow(roles)==32L)
  for(i in seq_along(folds)) {
    x <- folds[[i]]
    for(k in names(registry)) stopifnot(identical(as.character(x$fold[[k]]),registry[[k]][i]))
    for(k in names(x$roles)) {
      ids <- x$roles[[k]]$match_id
      record <- roles[roles$fold_id==x$fold$fold_id & roles$role==k,]
      stopifnot(nrow(record)==1L, length(ids)==as.integer(record$fixture_count),
                identical(paste(ids,collapse="|"),record$fixture_ids))
      if (k!="assessment") x$roles[[k]] <- x$roles[[k]]["match_id"]
    }
    folds[[i]] <- x
  }
  folds
}

# Adapt only the two calibration hooks of the sealed forward implementation.
# Local copies keep the original experiment and the venue comparator unchanged.
revised_predict_fold <- local({
  study_fit_bands <- function(train,temperature,breaks,continuous) {
    stopifnot(identical(breaks,c(.2,.7)),identical(continuous,.1))
    revised_fit(train,temperature)
  }
  forward_transform <- function(raw,calibrator,bands) {
    if(is.null(bands)) return(phase19_production_transform(raw,calibrator))
    stopifnot(bands$continuous==.05,bands$away==1.75,bands$home==2.25)
    raw[forward_prob] <- as.data.frame(revised_predict(bands,as.matrix(raw[forward_prob])))
    raw
  }
  forward_select <- forward_select
  environment(forward_select) <- environment()
  predict_fold <- forward_predict
  environment(predict_fold) <- environment()
  predict_fold
})

revised_parents <- function() {
  v <- list(snapshot=phase19_load_club_training_snapshot(),
            current=phase19_load_current_ucl_club_snapshot(),
            protocol=phase19_load_club_evaluation_protocol())
  stopifnot(all(vapply(v,function(p) identical(p$status,"ready") &&
    identical(p$authority_mode,"production") && identical(p$fixture_authority,FALSE),logical(1))))
  v
}

revised_train <- function(parents,root=revised_checkpoint,workers=4L) {
  frozen <- revised_authority()
  roles <- revised_roles()
  stopifnot(!dir.exists(root),workers>=1L,workers<=8L,
    phase19_club_rating_component_audit(parents$snapshot,parents$current,parents$snapshot$matches)$coverage_passed)
  stopifnot(dir.create(root,recursive=TRUE))
  saveRDS(frozen,file.path(root,"frozen.rds"))
  saveRDS(parents,file.path(root,"parents.rds"))
  for(label in c("A","B")) {
    for(batch in split(1:8,ceiling((1:8)/workers))) {
      jobs <- lapply(batch,function(i) callr::r_bg(function(root,label,i,x,frozen) {
        set.seed(19)
        source("scripts/fit_club_revised.R")
        stopifnot(identical(frozen,revised_authority()))
        v <- readRDS(file.path(root,"parents.rds"))
        fit <- do.call(revised_predict_fold,c(list(x=x),v))
        stopifnot(identical(frozen,revised_authority()),!is.null(fit$candidate$bands),
                  is.null(fit$incumbent$bands))
        path <- file.path(root,sprintf("%s%02d.rds",label,i))
        stopifnot(!file.exists(path))
        saveRDS(fit,path)
        c(label,Sys.getpid(),fit$fold$fold_id,club_review_sha(path))
      },args=list(root=root,label=label,i=i,x=roles[[i]],frozen=frozen)))
      for(job in jobs) {
        job$wait()
        cat(job$get_result(),"\n")
        flush.console()
      }
    }
  }
}

if(sys.nframe()==0L) {
  set.seed(19)
  revised_train(revised_parents())
}
