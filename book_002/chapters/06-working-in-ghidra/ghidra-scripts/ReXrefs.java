// ReXrefs.java ADDRESS - every reference TO an address: where it comes from, what kind, and which function contains the source.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
import ghidra.program.model.listing.*;
import ghidra.program.model.symbol.*;

public class ReXrefs extends GhidraScript {
    @Override
    public void run() throws Exception {
        Address to = toAddr(getScriptArgs()[0]);
        java.util.List<String> out = new java.util.ArrayList<>();
        for (Reference r : getReferencesTo(to)) {
            Function in = getFunctionContaining(r.getFromAddress());
            out.add(String.format("%s %-22s in %s", r.getFromAddress(), r.getReferenceType(), in == null ? "(no function)" : in.getName()));
        }
        java.util.Collections.sort(out);
        println(out.size() + " references to " + to);
        for (String s : out) println(s);
    }
}
