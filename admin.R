# Build a complete status table without downloading the submitted clinical records.
status_table <- function(storage) {
  keys <- storage$files()
  index <- seq_len(240)
  codes <- sprintf("SWP%03d", index)
  readers <- ceiling(index / 80)
  files <- paste0(readers, "_", codes, ".json")
  requests <- paste0(readers, "_correction_", codes, ".json")
  drafts <- grep("^[1-3]_draft_[[:alnum:]]+[.]json$", keys, value = TRUE)
  in_progress <- vapply(drafts, function(key) {
    record <- storage$read(key)
    if (is.null(record$exam$id_archivo)) return("")
    record$exam$id_archivo
  }, character(1))
  state <- ifelse(files %in% keys, "Enviada", ifelse(codes %in% in_progress, "Borrador", "Pendiente"))
  data.frame(code = codes, evaluator = readers, patient = ceiling(index / 4),
             study = rep(c("POCUS 1", "POCUS 2", "POCUS 3", "Transtorácico"), 60),
             legacy_draft = codes %in% in_progress[!endsWith(drafts, "_draft_account.json")] & state == "Borrador",
             state = state, correction = requests %in% keys, key = files)
}

# The dashboard is mounted exclusively for the administrator.
admin_ui <- function() {
  tagList(
    tags$section(
      h2("Seguimiento de evaluaciones"),
      div(class = "actions", actionButton("refresh", "Actualizar"),
          downloadButton("download_excel", "Descargar Excel", class = "btn-primary")),
      uiOutput("summary_panel"),
      actionButton("reset_all", "Restablecer toda la base", class = "btn-danger")
    ),
    tags$section(
      h2("Estudios"),
      div(class = "filters",
          selectInput("filter_owner", "Evaluador", c("Todos" = "0", setNames(1:3, paste("Evaluador", 1:3))), selectize = FALSE),
          selectInput("filter_state", "Estado", c("Todos", "Pendiente", "Borrador", "Enviada", "Corrección solicitada"), selectize = FALSE),
          textInput("filter_code", "Buscar por ID", placeholder = "SWP001")),
      uiOutput("study_list")
    ),
    tags$section(id = "record_panel", h2("Detalle de la evaluación"), uiOutput("record_panel_body"))
  )
}

# Render progress counts from a single snapshot, including correction requests as a subset.
summary_panel <- function(snapshot) {
  data <- snapshot$data
  if (is.null(data)) return(p("Esperando respuesta de Dropbox…"))
  tagList(
    p(class = "stamp", paste("Actualización cada 10 s · Última lectura", snapshot$stamp, "UTC")),
    div(class = "metrics", lapply(c("Enviada", "Borrador", "Pendiente", "Corrección solicitada"), function(state) {
      number <- if (state == "Corrección solicitada") sum(data$correction) else sum(data$state == state)
      div(strong(number), state)
    })),
    lapply(1:3, function(id) {
      count <- sum(data$evaluator == id & data$state == "Enviada")
      div(class = "track", span(paste("Evaluador", id)), tags$progress(value = count, max = 80),
          strong(sprintf("%d / 80", count)))
    }),
    p(paste(sum(data$state == "Enviada"), "de 240 enviadas ·",
            sum(tapply(data$state == "Enviada", data$patient, sum) == 4), "de 60 pacientes completos"))
  )
}

# Escape all record values through Shiny tags. No raw HTML from user input.
record_view <- function(record) {
  data <- export_row(record)
  dictionary <- export_dictionary()
  field <- function(key) {
    value <- data[[key]]
    if (is.na(value)) return("—")
    if (key %in% manual) {
      item <- questions[[key]]
      if (can_skip(key) && value == 999) return("No evaluable")
      if (length(item) == 2) return(names(item[[2]])[item[[2]] == value])
    }
    if (is.numeric(value)) return(format(round(value, 3), trim = TRUE))
    as.character(value)
  }
  tagList(h3(paste(record$id_archivo, "·", data$evaluacion)),
    lapply(unique(dictionary$vista), function(view) {
      items <- dictionary[dictionary$vista == view, ]
      tags$details(open = if (!nzchar(view)) "open" else NULL,
        tags$summary(if (nzchar(view)) view else "Datos de la evaluación"),
        lapply(seq_len(nrow(items)), function(i) {
          div(class = "measure", span(items$descripcion[i]), strong(field(items$variable[i])))
        }))
    }))
}

# Return the exact keys tied to this ID. Other drafts from the same reader are unrelated.
study_keys <- function(storage, code, state) {
  stopifnot(length(code) == 1, grepl("^SWP[0-9]{3}$", code))
  id <- ceiling(as.integer(substring(code, 4)) / 80)
  stopifnot(id %in% 1:3, state %in% c("Enviada", "Borrador"))
  keys <- storage$files()
  target <- paste0(id, "_", code, ".json")
  correction <- paste0(id, "_correction_", code, ".json")
  drafts <- grep(paste0("^", id, "_draft_[[:alnum:]]+[.]json$"), keys, value = TRUE)
  matches <- Filter(function(key) {
    draft <- storage$read(key)
    identical(draft$exam$id_archivo, code)
  }, drafts)
  submitted <- target %in% keys
  stopifnot(identical(submitted, state == "Enviada"), submitted || length(matches) > 0)
  c(intersect(correction, keys), matches, intersect(target, keys))
}

# Only study data can be removed. Exclude workbooks, settings and other files.
active_keys <- function(keys) {
  grep("^[1-3]_(SWP[0-9]{3}|draft_[[:alnum:]]+|correction_SWP[0-9]{3})[.]json$", keys, value = TRUE)
}

# Create a complete workbook with submitted rows plus recoverable drafts and requests.
backup_base <- function(storage, keys, target) {
  destination <- tempfile(fileext = ".xlsx")
  on.exit(unlink(destination), add = TRUE)
  records <- setNames(lapply(keys, storage$read), keys)
  stopifnot(all(lengths(records) > 0))
  frozen <- list(files = function() keys, read = function(key) records[[key]])
  # Split long serialized records below Excel's cell limit.
  raw_rows <- lapply(keys, function(key) {
    value <- as.character(record_json(records[[key]]))
    starts <- seq(1L, nchar(value), by = 14000L)
    data.frame(archivo = key, parte = seq_along(starts),
               datos_json = substring(value, starts, starts + 13999L))
  })
  now <- Sys.time()
  info <- data.frame(fecha_utc = format(now, "%Y-%m-%d %H:%M:%S", tz = "UTC"),
                     alcance = target, usuario = "administrador")
  export_workbook(frozen, destination, list(Respaldo = do.call(rbind, raw_rows), Control = info))
  bytes <- readBin(destination, "raw", n = file.size(destination))
  stopifnot(length(bytes) > 0)
  stem <- paste0("base_ecocardio_", format(now, "%Y%m%d", tz = "UTC"))
  existing <- tolower(storage$files())
  name <- paste0(stem, ".xlsx")
  i <- 0L
  while (name %in% existing) {
    i <- i + 1L
    name <- sprintf("%s_%02d.xlsx", stem, i)
  }
  stopifnot(isTRUE(storage$backup(name, bytes)))
  name
}

# Compare revisions again after backup and delete only the verified versions.
reset_records <- function(storage, target) {
  # Serialize administrator actions while readers pause their autosaves.
  lock <- "restableciendo.json"
  stopifnot(isTRUE(storage$write(lock, list(at = Sys.time()), replace = FALSE)))
  on.exit(storage$remove(lock), add = TRUE)
  before <- storage$versions()
  all_keys <- active_keys(names(before))
  keys <- if (target$global) all_keys else study_keys(storage, target$code, target$state)
  stopifnot(length(keys) > 0, all(keys %in% all_keys))
  backup <- backup_base(storage, all_keys, target$code)
  after <- storage$versions()
  stopifnot(identical(before[keys], after[keys]))
  if (target$global) stopifnot(setequal(all_keys, active_keys(names(after))))
  for (key in keys) storage$remove_version(key, before[[key]])
  remaining <- storage$files()
  stopifnot(!any(keys %in% remaining))
  if (target$global) stopifnot(!length(active_keys(remaining)))
  backup
}
