# Serialize records as UTF-8 JSON, including unavailable measurements as null.
record_json <- function(record) {
  jsonlite::toJSON(record, auto_unbox = TRUE, na = "null", digits = NA, POSIXt = "ISO8601")
}

# Local development uses the synchronized directory, outside the Git project.
local_store <- function(root) {
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  stopifnot(dir.exists(root))
  path <- function(key) file.path(root, key)
  list(
    files = function() list.files(root),
    # Version checks protect newer local edits from a stale confirmation.
    versions = function() {
      keys <- list.files(root, pattern = "[.]json$")
      setNames(unname(tools::md5sum(path(keys))), keys)
    },
    backup = function(key, bytes) {
      if (file.exists(path(key))) return(FALSE)
      writeBin(bytes, path(key))
      identical(readBin(path(key), "raw", n = length(bytes) + 1L), bytes)
    },
    remove_version = function(key, rev) {
      stopifnot(identical(unname(tools::md5sum(path(key))), rev))
      stopifnot(unlink(path(key)) == 0)
    },
    read = function(key) {
      if (!file.exists(path(key))) return(NULL)
      jsonlite::read_json(path(key))
    },
    write = function(key, record, replace = TRUE) {
      if (!replace && file.exists(path(key))) return(FALSE)
      writeLines(record_json(record), path(key), useBytes = TRUE)
      TRUE
    },
    remove = function(key) unlink(path(key))
  )
}

# Limit API calls to generated pilot filenames under the configured folder.
dropbox_store <- function(config, perform = httr2::req_perform) {
  folder <- if (isTRUE(config$app_folder)) "" else "/HU/CESPEd/Cardio/Tesis/pocus_data"
  path <- function(key) {
    stopifnot(grepl("^[a-zA-Z0-9_]+[.](json|xlsx)$", key))
    paste0(folder, "/", key)
  }

  # Exchange a private offline authorization for short-lived bearer tokens.
  token <- NULL
  expires <- 0
  access <- function() {
    if (as.numeric(Sys.time()) >= expires) {
      result <- httr2::request("https://api.dropboxapi.com/oauth2/token") |>
        httr2::req_body_form(grant_type = "refresh_token", client_id = config$key,
                            refresh_token = config$refresh) |>
        httr2::req_timeout(12) |>
        perform() |>
        httr2::resp_body_json()
      token <<- result$access_token
      expires <<- as.numeric(Sys.time()) + result$expires_in - 120
    }
    token
  }

  # Handle only expected conflicts. Never treat an outage as an empty folder.
  call_api <- function(action, args, body = NULL, allowed = NULL) {
    content <- action %in% c("download", "upload")
    host <- if (content) "content" else "api"
    url <- paste0("https://", host, ".dropboxapi.com/2/files/", action)
    request <- httr2::request(url) |>
      httr2::req_method("POST") |>
      httr2::req_auth_bearer_token(access()) |>
      httr2::req_timeout(15) |>
      httr2::req_error(is_error = function(response) FALSE)
    if (content) {
      request <- httr2::req_headers(request, "Dropbox-API-Arg" = as.character(record_json(args)))
      if (!is.null(body)) {
        request <- httr2::req_body_raw(request, if (is.raw(body)) body else charToRaw(enc2utf8(record_json(body))),
                                       type = "application/octet-stream")
      }
    } else {
      request <- httr2::req_body_json(request, args, auto_unbox = TRUE)
    }
    response <- perform(request)
    if (httr2::resp_status(response) == 409 && !is.null(allowed)) {
      reason <- httr2::resp_body_json(response)$error_summary
      if (startsWith(reason, allowed)) return(NULL)
    }
    httr2::resp_check_status(response)
    if (action == "download" && endsWith(args$path, ".xlsx")) return(httr2::resp_body_raw(response))
    httr2::resp_body_json(response, check_type = FALSE, simplifyVector = FALSE)
  }

  # Follow pagination without retrieving any submitted evaluation contents.
  files <- function(versions = FALSE) {
    page <- call_api("list_folder", list(path = folder))
    keys <- character()
    repeat {
      entries <- page$entries
      if (versions) entries <- Filter(function(item) !is.null(item$rev), entries)
      block <- vapply(entries, function(item) item$name, character(1))
      if (versions) block <- setNames(vapply(entries, function(item) item$rev, character(1)), block)
      keys <- c(keys, block)
      if (!isTRUE(page$has_more)) break
      page <- call_api("list_folder/continue", list(cursor = page$cursor))
    }
    keys
  }

  # Dropbox enforces create-only submission across simultaneous workers.
  list(files = files,
       versions = function() files(TRUE),
       # Create a new workbook, then verify every byte before allowing a reset.
       backup = function(key, bytes) {
         args <- list(path = path(key), mode = "add", autorename = FALSE,
                      strict_conflict = TRUE, mute = TRUE)
         result <- call_api("upload", args, bytes, allowed = "path/conflict")
         if (is.null(result)) return(FALSE)
         identical(call_api("download", list(path = path(key))), bytes)
       },
       remove_version = function(key, rev) {
         call_api("delete_v2", list(path = path(key), parent_rev = rev))
       },
       read = function(key) call_api("download", list(path = path(key)), allowed = "path/not_found"),
       write = function(key, record, replace = TRUE) {
         args <- list(path = path(key), mode = if (replace) "overwrite" else "add",
                      autorename = FALSE, strict_conflict = !replace, mute = TRUE)
         !is.null(call_api("upload", args, record, allowed = "path/conflict"))
       },
       remove = function(key) call_api("delete_v2", list(path = path(key)), allowed = "path_lookup/not_found"))
}
