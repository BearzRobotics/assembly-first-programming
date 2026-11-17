"""Shared by the Chapter 32 solutions: find the chapter, and run a supervisor on a configuration in a temporary directory."""
import os
import sys

CH = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "32-project-process-supervisor"))
sys.path.insert(0, CH)
import accept  # noqa: E402

MINISUP = os.path.join(CH, "zig-out", "bin", "minisup")
