" GSQL, the query language of TigerGraph: colors where the gsql-lsp server does not run.
if exists("b:current_syntax")
  finish
endif

syntax case ignore
syntax keyword gsqlStatement CREATE OR REPLACE DROP ALTER ADD USE BEGIN END INSTALL INTERPRET RUN GRAPH QUERY DISTRIBUTED
syntax keyword gsqlStatement FUNCTION RETURNS RETURN SYNTAX API FOR LOADING JOB SCHEMA_CHANGE GLOBAL DEFINE FILENAME HEADER
syntax keyword gsqlStatement LOAD TO INTO VALUES USING SEPARATOR EOL QUOTE WITH DEFAULT ATTRIBUTE PRIMARY KEY PRIMARY_ID
syntax keyword gsqlStatement PRIMARY_ID_AS_ATTRIBUTE STATS DIRECTED UNDIRECTED REVERSE_EDGE DISCRIMINATOR TYPEDEF AS
syntax keyword gsqlStatement SELECT FROM WHERE ACCUM HAVING GROUP ORDER BY ASC DESC LIMIT OFFSET SAMPLE UNION INTERSECT MINUS
syntax keyword gsqlStatement INSERT DELETE UPDATE PRINT LOG
syntax match gsqlStatement "\<POST[-_]ACCUM\>"
syntax keyword gsqlConditional IF THEN ELSE CASE WHEN
syntax keyword gsqlRepeat WHILE FOREACH DO IN RANGE CONTINUE BREAK
syntax keyword gsqlException TRY CATCH RAISE EXCEPTION
syntax keyword gsqlOperator AND NOT LIKE BETWEEN IS ESCAPE
syntax keyword gsqlConstant TRUE FALSE NULL
syntax keyword gsqlType INT UINT FLOAT DOUBLE BOOL STRING DATETIME VERTEX EDGE SET BAG LIST MAP TUPLE JSONOBJECT JSONARRAY FILE
syntax match gsqlType "\<\h\w*Accum\>"

syntax match gsqlFunction "\<\h\w*\ze("
syntax match gsqlAccumulator "@@\?\h\w*"
syntax match gsqlColumn "\$\(\d\+\|\"[^\"]*\"\)"
syntax match gsqlNumber "\<\d\+\(\.\d\+\)\?\(e[-+]\?\d\+\)\?\>"
syntax region gsqlString start=+"+ skip=+\\.+ end=+"+ oneline
syntax region gsqlString start=+'+ skip=+\\.+ end=+'+ oneline
syntax keyword gsqlTodo TODO FIXME NOTE contained
syntax match gsqlComment "\(//\|#\).*" contains=gsqlTodo,@Spell
syntax region gsqlComment start="/\*" end="\*/" contains=gsqlTodo,@Spell

highlight default link gsqlStatement Statement
highlight default link gsqlConditional Conditional
highlight default link gsqlRepeat Repeat
highlight default link gsqlException Exception
highlight default link gsqlOperator Operator
highlight default link gsqlConstant Boolean
highlight default link gsqlType Type
highlight default link gsqlFunction Function
highlight default link gsqlAccumulator Identifier
highlight default link gsqlColumn Identifier
highlight default link gsqlNumber Number
highlight default link gsqlString String
highlight default link gsqlTodo Todo
highlight default link gsqlComment Comment

let b:current_syntax = "gsql"
