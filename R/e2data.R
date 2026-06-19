# ============================================================
# E2+ Macro Data API — Cliente R
# ============================================================

# ------------------------------------------------------------
# Ambiente interno — token em cache
# ------------------------------------------------------------
.e2_env <- new.env(parent = emptyenv())
.e2_env$token       <- NULL
.e2_env$token_exp   <- NULL


# ------------------------------------------------------------
# Obter token OAuth 2.0 (com cache)
# ------------------------------------------------------------
.e2_get_token <- function() {

  # Reutilizar token se ainda válido (com margem de 60s)
  if (!is.null(.e2_env$token) && Sys.time() < (.e2_env$token_exp - 60)) {
    return(.e2_env$token)
  }

  tenant_id     <- Sys.getenv("E2_TENANT_ID")
  client_id     <- Sys.getenv("E2_CLIENT_ID")
  client_secret <- Sys.getenv("E2_CLIENT_SECRET")
  scope         <- Sys.getenv("E2_API_SCOPE")

  if (any(c(tenant_id, client_id, client_secret, scope) == "")) {
    stop(
      "Vari\u00e1veis de ambiente n\u00e3o configuradas.\n",
      "Configure: E2_TENANT_ID, E2_CLIENT_ID, E2_CLIENT_SECRET, E2_API_SCOPE"
    )
  }

  url <- paste0(
    "https://login.microsoftonline.com/", tenant_id, "/oauth2/v2.0/token"
  )

  resp <- request(url) |>
    req_body_form(
      grant_type    = "client_credentials",
      client_id     = client_id,
      client_secret = client_secret,
      scope         = scope
    ) |>
    req_error(is_error = \(r) FALSE) |>
    req_perform()

  if (resp_status(resp) != 200) {
    stop("Erro ao obter token: ", resp_body_string(resp))
  }

  data <- resp_body_json(resp)

  .e2_env$token     <- data$access_token
  .e2_env$token_exp <- Sys.time() + data$expires_in

  return(.e2_env$token)
}


# ------------------------------------------------------------
# Chamada genérica à API
# ------------------------------------------------------------
.e2_request <- function(path, params = list()) {

  base_url <- Sys.getenv("E2_API_BASE_URL")
  if (base_url == "") {
    stop("Vari\u00e1vel E2_API_BASE_URL n\u00e3o configurada.")
  }

  token <- .e2_get_token()
  url   <- paste0(base_url, "/", path)

  resp <- request(url) |>
    req_headers(Authorization = paste("Bearer", token)) |>
    req_url_query(!!!params) |>
    req_error(is_error = \(r) FALSE) |>
    req_perform()

  status <- resp_status(resp)

  if (status == 401) stop("N\u00e3o autorizado. Verifique as credenciais.")
  if (status == 404) stop("Recurso n\u00e3o encontrado: ", path)
  if (status >= 500) stop("Erro interno da API: ", resp_body_string(resp))

  resp_body_json(resp, simplifyVector = TRUE)
}


# ------------------------------------------------------------
# .e2_fetch_wide() -- helper interno: busca tags e retorna wide
# ------------------------------------------------------------
.e2_fetch_wide <- function(tags, date_from = NULL, date_to = NULL) {

  params <- list(tags = paste(tags, collapse = ","))
  if (!is.null(date_from)) params$date_from <- date_from
  if (!is.null(date_to))   params$date_to   <- date_to

  result <- .e2_request("v1/observations", params)

  if (length(result$data) == 0) return(NULL)

  df_long <- as.data.frame(result$data)
  df_long$date  <- as.Date(df_long$date)
  df_long$value <- as.numeric(df_long$value)

  df_wide <- df_long |>
    pivot_wider(names_from = "tag", values_from = "value") |>
    arrange(date)

  return(df_wide)
}


# ------------------------------------------------------------
# e2_get() -- buscar observacoes (retorna wide ou lista)
# ------------------------------------------------------------
#' Busca observações de uma ou mais séries econômicas.
#'
#' @param tags      Character vector com uma ou mais tags (ex: `c("ipca_var", "brl_eop")`)
#' @param date_from Data inicial no formato `"YYYY-MM-DD"` (opcional)
#' @param date_to   Data final no formato `"YYYY-MM-DD"` (opcional)
#' @param predict   Se `TRUE`, inclui projeções. Retorna uma lista com elementos:
#'                  `$historic`, `$pred_m_base`, `$pred_m_optim`, `$pred_m_pessim`,
#'                  `$pred_q_base`, `$pred_q_optim`, `$pred_q_pessim`,
#'                  `$pred_y_base`, `$pred_y_optim`, `$pred_y_pessim`.
#'                  Elementos `NULL` quando não há projeções disponíveis.
#'
#' @return Se `predict = FALSE` (padrão): data.frame wide com `date` + uma coluna por tag.
#'         Se `predict = TRUE`: lista nomeada com histórico e projeções por cenário/frequência.
#'
#' @examples
#' \dontrun{
#' # Historico apenas
#' df <- e2_get("ipca_var", date_from = "2020-01-01")
#'
#' # Com projecoes
#' result <- e2_get(c("ipca_var", "brl_eop"), date_from = "2020-01-01", predict = TRUE)
#' result$historic
#' result$pred_m_base
#' result$pred_y_base   # NULL se nao houver projecao anual
#' }
#' @export
e2_get <- function(tags, date_from = NULL, date_to = NULL, predict = FALSE) {

  if (missing(tags) || length(tags) == 0) {
    stop("Informe pelo menos uma tag.")
  }

  tags <- trimws(tags)

  # --- Modo simples (sem projecoes) ---
  if (!predict) {
    params <- list(tags = paste(tags, collapse = ","))
    if (!is.null(date_from)) params$date_from <- date_from
    if (!is.null(date_to))   params$date_to   <- date_to

    result <- .e2_request("v1/observations", params)

    if (length(result$data) == 0) {
      message("Nenhuma observa\u00e7\u00e3o encontrada para os filtros informados.")
      return(data.frame(date = as.Date(character())))
    }

    df_long <- as.data.frame(result$data)
    df_long$date  <- as.Date(df_long$date)
    df_long$value <- as.numeric(df_long$value)

    df_wide <- df_long |>
      pivot_wider(names_from = "tag", values_from = "value") |>
      arrange(date)

    return(df_wide)
  }

  # --- Modo predict = TRUE ---

  # Sufixos de projecao por frequencia e cenario
  suffixes <- list(
    pred_m_base   = "_pred_m_base",
    pred_m_optim  = "_pred_m_optim",
    pred_m_pessim = "_pred_m_pessim",
    pred_q_base   = "_pred_q_base",
    pred_q_optim  = "_pred_q_optim",
    pred_q_pessim = "_pred_q_pessim",
    pred_y_base   = "_pred_y_base",
    pred_y_optim  = "_pred_y_optim",
    pred_y_pessim = "_pred_y_pessim"
  )

  # Descobrir quais tags de projecao existem + seus first_pred_date
  existing_pred  <- c()
  pred_meta      <- list()  # tag -> first_pred_date

  for (tag in tags) {
    tryCatch({
      cat_result <- .e2_request("v1/series", list(q = paste0(tag, "_pred")))
      if (!is.null(cat_result$series) && length(cat_result$series) > 0) {
        found    <- cat_result$series$tag
        expected <- unlist(lapply(suffixes, function(sfx) paste0(tag, sfx)))
        matched  <- found[found %in% expected]
        existing_pred <- c(existing_pred, matched)

        # Guardar first_pred_date por tag de projecao
        for (ptag in matched) {
          idx <- which(cat_result$series$tag == ptag)
          fpd <- cat_result$series$first_pred_date[idx]
          pred_meta[[ptag]] <- if (!is.null(fpd) && !is.na(fpd) && fpd != "") {
            as.Date(fpd)
          } else {
            NULL
          }
        }
      }
    }, error = function(e) NULL)
  }

  # Buscar historico
  historic <- .e2_fetch_wide(tags, date_from = date_from, date_to = date_to)

  # Inicializar lista de resultado
  result_list <- list(historic = historic)
  for (nm in names(suffixes)) result_list[[nm]] <- NULL

  # Para cada sufixo, buscar as tags que existem usando first_pred_date como date_from
  for (nm in names(suffixes)) {
    sfx      <- suffixes[[nm]]
    tags_sfx <- existing_pred[grepl(paste0(sfx, "$"), existing_pred)]

    if (length(tags_sfx) == 0) next

    # Determinar date_from para projecoes: minimo dos first_pred_date das tags deste grupo
    fpds <- Filter(Negate(is.null), lapply(tags_sfx, function(t) pred_meta[[t]]))
    pred_date_from <- if (length(fpds) > 0) as.character(min(do.call(c, fpds))) else NULL

    df <- .e2_fetch_wide(tags_sfx, date_from = pred_date_from)

    if (!is.null(df)) {
      # Renomear colunas removendo o sufixo para facilitar comparacao com historico
      names(df) <- gsub(sfx, "", names(df), fixed = TRUE)
      result_list[[nm]] <- df
    }
  }

  return(result_list)
}


# ------------------------------------------------------------
# e2_series() -- metadados de uma serie especifica
# ------------------------------------------------------------
#' Retorna os metadados de uma série específica.
#'
#' @param tag Tag da série (ex: `"ipca_var"`)
#'
#' @return list com os metadados da série
#'
#' @examples
#' \dontrun{
#' meta <- e2_series("ipca_var")
#' }
#' @export
e2_series <- function(tag) {

  if (missing(tag) || nchar(trimws(tag)) == 0) {
    stop("Informe uma tag.")
  }

  result <- .e2_request(paste0("v1/series/", trimws(tag)))
  return(result)
}


# ------------------------------------------------------------
# e2_catalog() -- listar series disponiveis
# ------------------------------------------------------------
#' Lista o catálogo de séries disponíveis, com filtros opcionais.
#'
#' @param source    Filtrar por fonte      (ex: `"IBGE"`)
#' @param region    Filtrar por região     (ex: `"MG"`)
#' @param sector    Filtrar por setor      (ex: `"Preços"`)
#' @param frequency Filtrar por frequência (ex: `"Mensal"`)
#' @param q         Busca livre em tag, nome e descrição
#'
#' @return data.frame com o catálogo de séries
#'
#' @examples
#' \dontrun{
#' catalogo <- e2_catalog()
#' catalogo <- e2_catalog(sector = "Precos")
#' catalogo <- e2_catalog(source = "IBGE", region = "Brasil")
#' catalogo <- e2_catalog(q = "IPCA")
#' }
#' @export
e2_catalog <- function(source = NULL, region = NULL, sector = NULL,
                       frequency = NULL, q = NULL) {

  params <- list()
  if (!is.null(source))    params$source    <- source
  if (!is.null(region))    params$region    <- region
  if (!is.null(sector))    params$sector    <- sector
  if (!is.null(frequency)) params$frequency <- frequency
  if (!is.null(q))         params$q         <- q

  result <- .e2_request("v1/series", params)

  if (result$count == 0) {
    message("Nenhuma s\u00e9rie encontrada para os filtros informados.")
    return(data.frame())
  }

  df <- as.data.frame(result$series)

  if ("last_available_date" %in% names(df)) {
    df$last_available_date <- as.Date(df$last_available_date)
  }

  if ("first_pred_date" %in% names(df)) {
    df$first_pred_date <- as.Date(df$first_pred_date)
  }

  return(df)
}


# ------------------------------------------------------------
# e2_health() -- verificar status da API
# ------------------------------------------------------------
#' Verifica se a API está operacional.
#'
#' @return list invisível com status, database, series_count e observations_count
#'
#' @examples
#' \dontrun{
#' e2_health()
#' }
#' @export
e2_health <- function() {
  result <- .e2_request("v1/health")
  message(
    "Status: ", result$status,
    " | Database: ", result$database,
    " | S\u00e9ries: ", result$series_count,
    " | Observa\u00e7\u00f5es: ", result$observations_count
  )
  invisible(result)
}


# ------------------------------------------------------------
# e2_conectar() -- conectar a API com retentativas
# ------------------------------------------------------------
#' Verifica a conectividade com a API, com até 7 tentativas automáticas.
#'
#' Exibe uma animação de espera entre as tentativas. Em caso de sucesso,
#' imprime o status da API. Em caso de falha após todas as tentativas,
#' exibe mensagem de erro.
#'
#' @return list invisível com status da API em caso de sucesso, ou NULL em caso de falha.
#'
#' @examples
#' \dontrun{
#' e2_conectar()
#' }
#' @export
e2_conectar <- function() {

  for (i in 1:7) {
    cat("\rConectando   ")
    flush.console()

    status <- tryCatch({
      .e2_request("v1/health")
    }, error = function(e) {
      NULL
    })

    if (!is.null(status)) {

      cat("\r                \n")
      message(
        "Status: ", status$status,
        " | Database: ", status$database,
        " | S\u00e9ries: ", status$series_count,
        " | Observa\u00e7\u00f5es: ", status$observations_count
      )

      return(invisible(status))
    }

    if (i < 7) {
      for (j in 1:10) {
        pontos  <- strrep(".", j %% 4)
        espacos <- strrep(" ", 3 - (j %% 4))

        cat(sprintf("\rConectando %s%s", pontos, espacos))
        flush.console()
        Sys.sleep(0.5)
      }
    }
  }

  cat("\rFalha ao conectar.      \n")
  invisible(NULL)
}
