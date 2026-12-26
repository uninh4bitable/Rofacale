#!/usr/bin/env python3
"""inks.css as the theme export writes it, for the inks of a flesh.glsl. Run by build.sh."""
import importlib.util, os, re, sys

here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("export", os.path.join(here, "../../config/birthday/shell/scripts/apply-app-theme.py"))
export = importlib.util.module_from_spec(spec); spec.loader.exec_module(export)
inks = [int(v, 16) for v in re.findall(r"0x([0-9a-fA-F]+)u", re.search(r"INK\[\d+\] = (.*)", open(sys.argv[1]).read())[1])]
sys.stdout.write(export.zen_css(inks))
