// ReCallGraph.java <function name | 0xADDRESS> [depth] - print the functions called from a function, as an indented tree.
// Each line: indentation = depth, entry address, size in bytes, name. A call into a shared library (a PLT stub) is marked [import]
// and not followed; a function already printed higher up is marked (see above).
// Calls through a pointer are invisible to this script (and to Ghidra's own call graph): that is the lesson of Chapter 7.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.*;
import ghidra.program.model.symbol.*;
import ghidra.program.model.address.*;
import java.util.*;

public class ReCallGraph extends GhidraScript {
    Set<Address> seen = new HashSet<>();

    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        int depth = a.length > 1 ? Integer.parseInt(a[1]) : 2;
        Function f = a[0].startsWith("0x") ? getFunctionContaining(toAddr(Long.decode(a[0]))) : null;
        if (f == null && !a[0].startsWith("0x")) {
            for (Function g : currentProgram.getFunctionManager().getFunctions(true)) if (g.getName().equals(a[0])) { f = g; break; }
        }
        if (f == null) { println("no function at " + a[0]); return; }
        walk(f, 0, depth);
    }

    void walk(Function f, int level, int max) {
        String pad = "  ".repeat(level);
        boolean again = !seen.add(f.getEntryPoint());
        boolean imported = f.isThunk() || f.isExternal();       // a stub in the procedure linkage table: a call into a shared library
        println(String.format("%s%s %d %s%s", pad, f.getEntryPoint(), f.getBody().getNumAddresses(), f.getName(), imported ? " [import]" : again ? " (see above)" : ""));
        if (imported || again || level >= max) return;
        TreeMap<Address, Function> callees = new TreeMap<>();
        for (Address from : addressesOf(f)) {
            for (Reference r : getReferencesFrom(from)) {
                if (!r.getReferenceType().isCall()) continue;
                Function c = getFunctionAt(r.getToAddress());
                if (c != null) callees.putIfAbsent(c.getEntryPoint(), c);
            }
        }
        for (Function c : callees.values()) walk(c, level + 1, max);
    }

    List<Address> addressesOf(Function f) {
        List<Address> out = new ArrayList<>();
        InstructionIterator it = currentProgram.getListing().getInstructions(f.getBody(), true);
        while (it.hasNext()) out.add(it.next().getAddress());
        return out;
    }
}
