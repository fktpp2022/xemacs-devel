# Makefile for XEmacs development lisp code

# This file is part of XEmacs.

# XEmacs is free software; you can redistribute it and/or modify it
# under the terms of the GNU General Public License as published by the
# Free Software Foundation; either version 2, or (at your option) any
# later version.

# XEmacs is distributed in the hope that it will be useful, but WITHOUT
# ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
# FITNESS FOR A PARTICULAR PURPOSE.  See the GNU General Public License
# for more details.

# You should have received a copy of the GNU General Public License
# along with XEmacs; see the file COPYING.  If not, write to
# the Free Software Foundation, Inc., 59 Temple Place - Suite 330,
# Boston, MA 02111-1307, USA.

# This XEmacs package contains independent single file lisp packages

VERSION = 1.46
AUTHOR_VERSION =
MAINTAINER = XEmacs Development Team <xemacs-beta@xemacs.org>
PACKAGE = xemacs-devel
PKG_TYPE = single-file
REQUIRES = xemacs-base ispell mail-lib gnus
CATEGORY = standard

ELCS = bench.elc checkdoc.elc docref.elc eldoc.elc elp.elc eval-expr.elc \
	find-func.elc find-gc.elc hide-copyleft.elc ielm.elc \
	lisp-file-db.elc patcher.elc profile.elc pretty-print.elc \
	reposition.elc trace.elc patch-keywords.elc

TEXI_FILES = texi/patcher.texi
INFO_FILES = texi/patcher.info*

include ../../XEmacs.rules

GENERATED += custom-load.elc

all:: $(ELCS) auto-autoloads.elc custom-load.elc $(TEXI_FILES:%.texi=%.info)

html:
	$(MAKE) $(MFLAGS) -C texi html

srckit: srckit-std

binkit: binkit-common

clean::
	(cd texi; $(MAKE) clean)

distclean::
	(cd texi; $(MAKE) distclean)
