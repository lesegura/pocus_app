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
    if (is.null(record)) return("")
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
      uiOutput("summary_panel")
    ),
    tags$section(
      h2("Estudios"),
      div(class = "filters",
          selectInput("filter_owner", "Evaluador", c("Todos" = "0", setNames(1:3, paste("Evaluador", 1:3))), selectize = FALSE),
          selectInput("filter_state", "Estado", c("Todos", "Pendiente", "Borrador", "Enviada", "Corrección solicitada"), selectize = FALSE),
          textInput("filter_code", "Buscar por SWP", placeholder = "SWP001")),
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
