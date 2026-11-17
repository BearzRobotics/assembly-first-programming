// ReFuncForString.java <text> - for every defined string that contains <text>: print the string's address and, for each reference
// to it, the function that holds the reference: entry address, size in bytes, name. This is how a stripped program's functions are
// found: by what they mention.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.*;
import ghidra.program.model.symbol.*;

public class ReFuncForString extends GhidraScript {
    @Override
    public void run() throws Exception {
        String want = getScriptArgs()[0];
        for (Data d : currentProgram.getListing().getDefinedData(true)) {
            if (!d.hasStringValue()) continue;
            String v = String.valueOf(d.getValue());
            if (!v.contains(want)) continue;
            for (Reference r : getReferencesTo(d.getAddress())) {
                Function f = getFunctionContaining(r.getFromAddress());
                if (f != null) {
                    println(String.format("%s %d %s", f.getEntryPoint(), f.getBody().getNumAddresses(), f.getName()));
                }
            }
        }
    }
}
