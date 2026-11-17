// ReComment.java KIND ADDRESS TEXT - KIND is plate (a banner above a function), pre, eol (at the end of the line) or post.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;

public class ReComment extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        Address at = toAddr(a[1]);
        switch (a[0]) {
            case "plate": setPlateComment(at, a[2]); break;
            case "pre": setPreComment(at, a[2]); break;
            case "eol": setEOLComment(at, a[2]); break;
            case "post": setPostComment(at, a[2]); break;
            default: println("unknown kind " + a[0]); return;
        }
        println(a[0] + " comment set at " + at);
    }
}
