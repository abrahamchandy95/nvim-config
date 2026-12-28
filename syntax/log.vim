" Log files: the level of each line stands out, the rest steps back.
if exists("b:current_syntax")
  finish
endif
syntax match logString /"[^"]*"/
syntax match logKey /\v<[A-Za-z_][A-Za-z0-9_.-]*\ze\=/
syntax match logNumber /\v<\d+(\.\d+)*>/
syntax match logDate /\v\d{4}-\d\d-\d\d([T ]\d\d:\d\d:\d\d([.,]\d+)?(Z|[+-]\d\d:?\d\d)?)?/
syntax match logError /\v<(ERROR|ERR|FATAL|CRITICAL|PANIC|error|fatal|panic)>/
syntax match logWarn /\v<(WARN|WARNING|warn|warning)>/
syntax match logInfo /\v<(INFO|NOTICE|info)>/
syntax match logDebug /\v<(DEBUG|TRACE|debug|trace)>/
highlight default link logDate Comment
highlight default link logString String
highlight default link logKey Identifier
highlight default link logNumber Number
highlight default link logError DiagnosticError
highlight default link logWarn DiagnosticWarn
highlight default link logInfo DiagnosticInfo
highlight default link logDebug DiagnosticHint
let b:current_syntax = "log"
