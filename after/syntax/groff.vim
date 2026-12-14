if exists("b:groff_embedded_syntax")
  finish
endif
let b:groff_embedded_syntax = 1

silent! syntax clear nroffTable
silent! syntax clear nroffEquation
silent! syntax clear nroffPicture

syntax region groffTblBlock matchgroup=nroffRequest start="^\.TS\>" end="^\.TE\>" contains=groffTblOption,groffTblFormat,nroffComment
syntax keyword groffTblOption contained allbox box doublebox center expand tab nospaces linesize delim
syntax match groffTblFormat contained "^[lrcnas^|_ \t]\+\."

syntax region groffEqnBlock matchgroup=nroffRequest start="^\.EQ\>" end="^\.EN\>" contains=groffEqnKeyword,nroffComment
syntax keyword groffEqnKeyword contained delim define ndefine tdefine gsize gfont from to over sup sub sqrt sum int prod inf partial

syntax region groffPicBlock matchgroup=nroffRequest start="^\.PS\>" end="^\.PE\>" contains=groffPicKeyword,groffPicString,nroffComment
syntax keyword groffPicKeyword contained box circle ellipse arc line arrow spline move up down left right wid ht rad diam at with from to then
syntax region groffPicString contained start=+"+ skip=+\\"+ end=+"+

syntax match groffMomMacro "^\.\(TITLE\|SUBTITLE\|AUTHOR\|DOCTYPE\|PRINTSTYLE\|PAPER\|START\|HEADING\|PP\|LIST\|ITEM\|QUOTE\|BLOCKQUOTE\|FOOTNOTE\|TOC\)\>"

highlight default link groffTblOption Type
highlight default link groffTblFormat Special
highlight default link groffEqnKeyword Operator
highlight default link groffPicKeyword Function
highlight default link groffPicString String
highlight default link groffMomMacro Statement
