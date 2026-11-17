"""Shared by the Chapter 33 solutions: the chapter's directory, its fixtures and the images (built on demand)."""
import os
import sys

CH = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "33-project-filesystem-image-tool"))
sys.path.insert(0, CH)
import fixtures  # noqa: E402

IMAGES = os.path.join(CH, "out", "images")
if not os.path.exists(os.path.join(IMAGES, "manifest.json")):
    fixtures.build_all(IMAGES)
TOOL = os.path.join(CH, "zig-out", "bin", "imgtool")
