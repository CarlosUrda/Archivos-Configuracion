vim.g.mapleader = ' '
vim.g.maplocalleader = '\\'
require('dev.options')
require('dev.keys')
require('dev.events')
require('dev.lsp')
require('dev.quality')
require('dev.projects')
require('dev.extra').setup()
require('dev.plugins')
