// ReCallers.java <0xADDRESS> - print every function that contains a call to the function at ADDRESS: entry, size, name,
// and the address of the call instruction. This is "who uses this?" asked of a function.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.*;
import ghidra.program.model.symbol.*;
import ghidra.program.model.address.*;
import java.util.*;

public class ReCallers extends GhidraScript {
    @Override
    public void run() throws Exception {
        Address target = toAddr(Long.decode(getScriptArgs()[0]));
        TreeMap<String, String> lines = new TreeMap<>();
        for (Reference r : getReferencesTo(target)) {
            if (!r.getReferenceType().isCall()) continue;
            Function f = getFunctionContaining(r.getFromAddress());
            String who = f == null ? "(no function)" : String.format("%s %d %s", f.getEntryPoint(), f.getBody().getNumAddresses(), f.getName());
            lines.put(r.getFromAddress() + " " + who, who);
        }
        for (String k : lines.keySet()) println(k.substring(k.indexOf(' ') + 1) + "   call at " + k.substring(0, k.indexOf(' ')));
    }
}
