" plugin/vim_im_switch.vim - 插件入口
if exists('g:loaded_vim_im_switch')
  finish
endif
let g:loaded_vim_im_switch = 1

let g:vim_im_switch_version = '0.2.0'

" Windows: Python + PostMessage 切输入法；macOS: im-select CLI 切输入源。
" 两者都用异步 job，Vim 不等待；其他平台不注册。
if has('win32') || has('win64') || has('macunix')
  augroup vim_im_switch
    autocmd!
    autocmd InsertLeave * call vim_im_switch#InsertLeave()
    autocmd InsertEnter * call vim_im_switch#InsertEnter()
    " 只在 / 和 ? 搜索命令行切输入法，: 命令行不动。
    autocmd CmdlineEnter * call vim_im_switch#CmdlineEnter()
    autocmd CmdlineLeave * call vim_im_switch#CmdlineLeave()
    autocmd VimLeavePre * call vim_im_switch#Exit()
  augroup END

  command! -nargs=1 -complete=customlist,vim_im_switch#Complete IMSwitch call vim_im_switch#Switch(<q-args>)
endif
