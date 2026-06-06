# xemacs-devel - Emacs Lisp developer support.
cmake_minimum_required(VERSION 3.16)

if(NOT DEFINED XEMACS_PKG_INSTALL_PREFIX)
  project(xemacs-pkg-xemacs-devel VERSION 1.84 LANGUAGES NONE)
  list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../../cmake")
  find_package(XEmacs REQUIRED)
  include(XEmacsPackage)
  set(XEMACS_PKG_INSTALL_PREFIX "share/xemacs/xemacs-packages")
  set(XEMACS_PKG_SOURCE_DIR_xemacs-devel "${CMAKE_CURRENT_SOURCE_DIR}" CACHE INTERNAL "")
endif()

xemacs_add_package(
  NAME xemacs-devel
  VERSION 1.84
  PKG_TYPE single-file
  CATEGORY standard
  REQUIRES xemacs-base ispell mail-lib gnus rmail tm apel sh-script
    net-utils eterm ecrypto
  MAINTAINER "XEmacs Development Team <xemacs-beta@xemacs.org>"

  ELCS
    bench.elc checkdoc.elc docref.elc eldoc.elc elp.elc eval-expr.elc
    find-func.elc find-gc.elc hide-copyleft.elc ielm.elc
    lisp-file-db.elc patcher.elc profile.elc pretty-print.elc
    reposition.elc trace.elc patch-keywords.elc

  EXPLICIT_DOCS texi/patcher.texi
)
