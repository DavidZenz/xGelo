library(testthat)
target_test_source_root<-Sys.getenv("XGELO_CL_TARGET_TEST_PROJECT",unset="")
if(!nzchar(target_test_source_root)){
  target_test_source_root<-normalizePath(getwd(),mustWork=TRUE)
  while(!file.exists(file.path(target_test_source_root,"_targets.R"))){
    parent<-dirname(target_test_source_root);if(identical(parent,target_test_source_root))stop("CL target test root missing");target_test_source_root<-parent
  }
}
# Always clone code only, even if a caller's environment points at an installed
# project. Accepted data/models and the real target store are never copied.
sparse<-tempfile("ucl-target-sparse-");dir.create(sparse)
paths<-c("_targets.R","scripts/build_uefa_champions_league_outcomes.R","scripts/verify_phase20_contracts.R",
  "tests/testthat/helper_uefa_champions_league.R","tests/testthat/test_phase20_adversarial_regression.R",
  "tests/fixtures/phase20/ucl_target_graph_v2.json",paste0("R/",list.files(file.path(target_test_source_root,"R"),recursive=TRUE,full.names=FALSE)))
for(relative in paths){to<-file.path(sparse,relative);dir.create(dirname(to),recursive=TRUE,showWarnings=FALSE);stopifnot(file.copy(file.path(target_test_source_root,relative),to))}
target_test_source_root<-sparse
target_test_root<-normalizePath(target_test_source_root,mustWork=TRUE)
dir.create(file.path(target_test_root,".planning"),showWarnings=FALSE)
for(path in c("data/competition/accepted","data/competition/registries"))dir.create(file.path(target_test_root,path),recursive=TRUE,showWarnings=FALSE)
target_test_output<-Sys.getenv("XGELO_CL_TARGET_TEST_EVIDENCE",unset=tempfile("ucl-target-evidence-"));dir.create(target_test_output,recursive=TRUE,showWarnings=FALSE)

target_scope_source<-function(file,envir){
  lines<-readLines(file,warn=FALSE);start<-grep("^# Phase 20 uses one fixed production facade",lines)
  end<-grep("^list\\($",lines);stopifnot(length(start)==1L,length(end)==1L,end>start)
  for(expr in parse(text=paste(lines[start:(end-1L)],collapse="\n")))eval(expr,envir=envir)
  all<-parse(file);last<-as.list(all[[length(all)]])[-1L]
  selected<-Filter(function(x)is.call(x)&&identical(as.character(x[[1L]]),"tar_target")&&startsWith(as.character(x[[2L]]),"ucl20_"),last)
  envir$tar_target<-targets::tar_target
  eval(as.call(c(list(as.name("list")),selected)),envir=envir)
}
target_test_env<-new.env(parent=baseenv())
target_test_definitions<-target_scope_source(file.path(target_test_root,"_targets.R"),target_test_env)
target_test_registry<-jsonlite::read_json(file.path(target_test_root,"tests/fixtures/phase20/ucl_target_graph_v2.json"),simplifyVector=TRUE)
target_test_script<-file.path(target_test_root,".planning","scoped_targets.R")
writeLines(c(
 'scope<-environment();scope$tar_target<-targets::tar_target',
 'targets::tar_option_set(envir=scope,packages=character())',
 paste(deparse(target_scope_source),collapse="\n"),
 paste0('target_scope_source(',encodeString(file.path(target_test_root,"_targets.R"),quote='"'),',scope)')
),target_test_script)
# The function declaration is assigned explicitly; deparse() alone yields an
# unassigned function expression.
text<-readLines(target_test_script,warn=FALSE);at<-which(grepl("^function",text));text[at[[1L]]]<-paste0("target_scope_source<-",text[at[[1L]]]);writeLines(text,target_test_script)

test_that("full target source parses and exact v2 declarations execute",{
  expect_true(length(parse(file.path(target_test_root,"_targets.R")))>0L)
  manifest<-targets::tar_manifest(script=target_test_script,callr_function=NULL,envir=new.env(parent=baseenv()))
  expect_setequal(manifest$name,target_test_registry$node_names)
  expect_identical(length(target_test_definitions),14L)
  network<-targets::tar_network(script=target_test_script,store=file.path(target_test_root,".planning/network-store"),
    callr_function=NULL,envir=new.env(parent=baseenv()),targets_only=TRUE,outdated=FALSE)
  edges<-network$edges[,c("from","to"),drop=FALSE]
  actual<-paste(edges$from,edges$to,sep=" -> ");expected<-apply(target_test_registry$edges,1L,paste,collapse=" -> ")
  expect_setequal(actual,expected);expect_identical(nrow(edges),14L)
  utils::write.csv(manifest,file.path(target_test_output,"actual_target_manifest.csv"),row.names=FALSE)
  utils::write.csv(edges,file.path(target_test_output,"actual_target_edges.csv"),row.names=FALSE)
  commands<-as.list(tail(parse(file.path(target_test_root,"_targets.R")),1L)[[1L]])[-1L]
  cl<-Filter(function(x)is.call(x)&&identical(as.character(x[[1L]]),"tar_target")&&startsWith(as.character(x[[2L]]),"ucl20_"),commands)
  calls<-unlist(lapply(cl,function(x)all.names(x[[3L]],functions=TRUE)),use.names=FALSE)
  expect_identical(sum(calls=="phase20_ucl_target_execute"),1L)
  expect_false(any(c("ucl_run_simulation","ucl20_build_outcomes","phase14_resolve_approved_release")%in%calls))
})

test_that("helpers close over the fixed base-parent facade and a current cutoff",{
  namespace<-target_test_env$ucl20_target_runtime_envir
  expect_identical(parent.env(namespace),baseenv())
  expect_identical(namespace$.ucl_runtime_bound_root,target_test_root)
  helpers<-ls(target_test_env,pattern="^phase20_ucl_target_")
  expect_true(all(vapply(helpers,function(name)identical(environment(get(name,target_test_env)),namespace),logical(1))))
  cutoff<-target_test_env$phase20_ucl_target_cutoff();instant<-as.numeric(as.POSIXct(cutoff,format="%Y-%m-%dT%H:%M:%SZ",tz="UTC"))
  expect_true(is.finite(instant)&&abs(instant-as.numeric(Sys.time()))<2)
  expect_false(identical(cutoff,"2026-09-21T00:00:00Z"))
  expect_false(any(grepl("root|selector|release",names(formals(namespace$ucl_build_production_outcomes)))))
})

test_that("the ordinary complete targets script loads through the targets runtime", {
  withr::local_dir(target_test_root)
  manifest <- targets::tar_manifest(script = "_targets.R", fields = "name")
  cl <- manifest$name[startsWith(manifest$name, "ucl20_")]
  expect_length(cl, 14L)
  expect_setequal(cl, target_test_registry$node_names)
})

test_that("real file dependencies discover club generations and exclude national state",{
  e<-target_test_env;before<-e$phase20_ucl_target_inventory();made<-character()
  put<-function(path,content){absolute<-file.path(target_test_root,path);dir.create(dirname(absolute),recursive=TRUE,showWarnings=FALSE);writeLines(content,absolute);made<<-c(made,absolute)}
  on.exit(unlink(made),add=TRUE)
  put("data/competition/registries/ucl_source_current.json",'{"transaction_generation_path":"transactions/fixture-a","accepted_generation_path":"accepted/fixture-a"}')
  put("data/competition/ucl_source_generations/accepted/fixture-a/fixture.csv","fixture-only,not-authority")
  put("data/competition/ucl_source_generations/transactions/fixture-a/state.json",'{"fixture_only":true}')
  put("data/club/registries/current.json",'{"generation":"g-fixture"}')
  put("data/club/registries/generations/g-fixture/clubs.csv","fixture-only")
  put("data/club/history_current.json",'{"accepted_generation_id":"fixture-history"}')
  put("data/club/history_generations/fixture-history/accepted/matches.csv","fixture-only")
  put("data/club/fold_protocol_runtime/protocol_current.json",'{"generation_id":"fixture-folds"}')
  put("data/club/fold_protocol_runtime/generations/fixture-folds/fold_registry.csv","fixture-only")
  put("outputs/releases/club/approved_release.csv",'"release_id","release_manifest_path"\n"club-fixture","club-fixture/release_manifest.csv"')
  put("outputs/releases/club/club-fixture/release_manifest.csv","fixture-only-not-a-release")
  put("data/competition/rules/reviews/ucl-forecast-policy-v1/owner_review.json",'{"decision":"pending","fixture_only":true}')
  put("outputs/releases/national/fixture-never-consumed.txt","national marker")
  after<-e$phase20_ucl_target_inventory()
  expect_false(identical(before$inventory_sha256,after$inventory_sha256))
  tracked<-names(after$file_sha256)
  for(path in c("data/club/history_generations/fixture-history/accepted/matches.csv","data/club/fold_protocol_runtime/generations/fixture-folds/fold_registry.csv",
      "outputs/releases/club/club-fixture/release_manifest.csv","data/competition/rules/reviews/ucl-forecast-policy-v1/owner_review.json"))expect_true(path%in%tracked)
  expect_false(any(grepl("releases/national|uefa_nations|uefa_euro",tracked)))
  expect_false(after$production_eligible)
})

test_that("unsafe pointers symlinks and changed inventories cannot reach execution",{
  e<-target_test_env;pointer<-file.path(target_test_root,"data/competition/registries/ucl_source_current.json")
  on.exit(unlink(pointer),add=TRUE)
  writeLines('{"transaction_generation_path":"../../outside","accepted_generation_path":""}',pointer)
  expect_error(e$phase20_ucl_target_inventory(),"Unsafe CL source generation")
  unlink(pointer);path<-file.path(target_test_root,"data/club/history_sources.csv");dir.create(dirname(path),recursive=TRUE,showWarnings=FALSE)
  outside<-tempfile();writeLines("fixture",outside);on.exit(unlink(c(path,outside)),add=TRUE)
  expect_true(file.symlink(outside,path));expect_error(e$phase20_ucl_target_inventory(),"symlink");unlink(path)
  inventory<-e$phase20_ucl_target_inventory();wrong<-inventory;wrong$inventory_sha256<-strrep("0",64)
  expect_error(e$phase20_ucl_target_execute(wrong,inventory$files,e$phase20_ucl_target_cutoff()),"substituted")
  expect_error(e$phase20_ucl_target_execute(inventory,inventory$files,"2026-09-21T00:00:00Z"),"current UTC")
})

test_that("actual targets run once through genuine missing-parent gates without MC or writes",{
  store<-file.path(target_test_root,".planning/actual-target-store")
  before<-list.files(file.path(target_test_root,"outputs"),recursive=TRUE,all.files=TRUE)
  poison_names<-c("ucl_build_production_outcomes","phase14_resolve_approved_release")
  present<-vapply(poison_names,base::exists,logical(1),envir=.GlobalEnv,inherits=FALSE)
  saved<-lapply(poison_names,function(name)if(base::exists(name,.GlobalEnv,inherits=FALSE))get(name,.GlobalEnv,inherits=FALSE)else NULL)
  on.exit(for(i in seq_along(poison_names)){if(present[[i]])assign(poison_names[[i]],saved[[i]],.GlobalEnv)else rm(list=poison_names[[i]],envir=.GlobalEnv)},add=TRUE)
  for(name in poison_names)assign(name,function(...)stop("Poisoned national/global helper was inherited"),.GlobalEnv)
  execution_envir<-new.env(parent=baseenv())
  targets::tar_make(script=target_test_script,store=store,callr_function=NULL,envir=execution_envir,reporter="silent")
  result<-targets::tar_read_raw("ucl20_execution",store=store)
  expect_identical(result$status,"production_blocked")
  expect_true(is.na(result$original_parent_reason))
  expect_true("no_accepted_current_ucl"%in%result$reason_codes)
  expect_false(result$production_eligible);expect_false(result$persisted_output_validated_at_execution)
  expect_true(target_test_env$phase20_ucl_target_plain(result))
  expect_identical(list.files(file.path(target_test_root,"outputs"),recursive=TRUE,all.files=TRUE),before)
  for(name in names(target_test_registry$projection_tables)){
    projected<-targets::tar_read_raw(name,store=store)
    expect_identical(projected$status,result$status);expect_false(projected$production_eligible)
    expect_identical(projected$authority_mode,"non_authoritative_target_snapshot")
  }
  expect_true(base::exists("ucl20_target_runtime_envir",execution_envir,inherits=FALSE))
  expect_identical(length(ls(execution_envir$ucl20_target_runtime_envir$.ucl_runtime_cache,all.names=TRUE)),0L)
  expect_identical(sum(targets::tar_meta(store=store)$name=="ucl20_execution"),1L)
  saveRDS(result,file.path(target_test_output,"actual_missing_parent_snapshot.rds"))
  jsonlite::write_json(result,file.path(target_test_output,"actual_missing_parent_snapshot.json"),auto_unbox=TRUE,pretty=TRUE,na="null")
})

test_that("authority normalization failures cannot become cached blocked snapshots", {
  env <- target_test_env
  namespace <- env$ucl20_target_runtime_envir
  builder <- namespace$ucl_build_production_outcomes
  on.exit(assign("ucl_build_production_outcomes", builder, namespace), add = TRUE)
  namespace$ucl_build_production_outcomes <- function(...) {
    list(status = "production_blocked", normalization_error = TRUE,
      production_eligible = FALSE)
  }
  inventory <- env$phase20_ucl_target_inventory()
  expect_error(env$phase20_ucl_target_execute(inventory, inventory$files,
    env$phase20_ucl_target_cutoff()), "failed unexpectedly")
})

test_that("all non-Phase20 target source remains byte-identical",{
  source<-paste0(paste(readLines(file.path(target_test_root,"_targets.R"),warn=FALSE),collapse="\n"),"\n")
  begin<-regexpr("# Phase 20 uses one fixed production facade",source,fixed=TRUE)[[1L]]
  finish<-regexpr("\nlist(\n",source,fixed=TRUE)[[1L]]
  declarations<-regexpr("  # Phase 20 UCL target namespace (exact",source,fixed=TRUE)[[1L]]
  outside<-paste0(substr(source,1L,begin-1L),substr(source,finish,declarations-1L))
  expect_identical(digest::digest(outside,algo="sha256",serialize=FALSE),target_test_registry$non_phase20_source_sha256)
})

test_that("plain cached projections cannot serialize or grant model authority",{
  e<-target_test_env;inventory<-e$phase20_ucl_target_inventory()
  blocked<-e$phase20_ucl_target_snapshot("production_blocked",e$phase20_ucl_target_cutoff(),inventory,"fixture-comparison-only")
  for(value in list(new.env(parent=emptyenv()),function()NULL,quote(a+b)))expect_false(e$phase20_ucl_target_plain(value))
  expect_error(e$phase20_ucl_target_snapshot("production_ready",e$phase20_ucl_target_cutoff(),inventory,publication=list(token=new.env())),"opaque authority")
  forged<-unserialize(serialize(blocked,NULL));forged$production_eligible<-TRUE
  forged$snapshot_sha256<-digest::digest(forged[setdiff(names(forged),"snapshot_sha256")],algo="sha256")
  projected<-e$phase20_ucl_target_project(forged,"ucl20_build_status")
  expect_false(projected$production_eligible)
  bad<-blocked;bad$token<-new.env();expect_error(e$phase20_ucl_target_project(bad,"ucl20_build_status"),"plain CL")
})

test_that("versioned closed registries and aggregate graph validator agree",{
  registry_env<-new.env(parent=baseenv());before<-getwd();on.exit(setwd(before),add=TRUE);setwd(target_test_root)
  sys.source(file.path(target_test_root,"tests/testthat/helper_uefa_champions_league.R"),registry_env)
  expect_identical(registry_env$phase20_expected_target_graph_version,"ucl-fixed-target-graph-v2")
  expect_identical(registry_env$phase20_expected_target_names,as.character(target_test_registry$node_names))
  expect_identical(registry_env$phase20_expected_target_edges,as.matrix(target_test_registry$edges))
  verifier<-parse(file.path(target_test_root,"scripts/verify_phase20_contracts.R"))
  keep<-c("phase20_gate_target_section","phase20_gate_validate_target_graph")
  for(expr in verifier)if(is.call(expr)&&identical(expr[[1L]],as.name("<-"))&&is.symbol(expr[[2L]])&&as.character(expr[[2L]])%in%keep)eval(expr,registry_env)
  registry_env$phase20_gate_root<-target_test_root;registry_env$phase20_gate_abort<-function(...)stop(...);registry_env$setNames<-stats::setNames
  expect_true(isTRUE(registry_env$phase20_gate_validate_target_graph()))
})
