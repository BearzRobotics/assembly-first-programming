// ReBookmark.java ADDRESS CATEGORY TEXT - mark a place to come back to (kind Note); with no arguments, list every bookmark.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.*;

public class ReBookmark extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        if (a.length >= 3) createBookmark(toAddr(a[0]), a[1], a[2]);
        java.util.List<String> out = new java.util.ArrayList<>();
        java.util.Iterator<Bookmark> it = currentProgram.getBookmarkManager().getBookmarksIterator();
        while (it.hasNext()) {
            Bookmark b = it.next();
            out.add(String.format("%s %-5s %-12s %s", b.getAddress(), b.getTypeString(), b.getCategory(), b.getComment()));
        }
        java.util.Collections.sort(out);
        println(out.size() + " bookmarks");
        for (String s : out) println(s);
    }
}
