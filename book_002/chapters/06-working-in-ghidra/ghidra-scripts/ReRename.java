// ReRename.java ADDRESS NEWNAME - give the function at ADDRESS a name: your hypothesis, recorded in the program database.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.*;
import ghidra.program.model.symbol.SourceType;

public class ReRename extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        Function f = getFunctionAt(toAddr(a[0]));
        if (f == null) { println("no function at " + a[0]); return; }
        String old = f.getName();
        f.setName(a[1], SourceType.USER_DEFINED);
        println("renamed " + old + " -> " + f.getName());
    }
}
