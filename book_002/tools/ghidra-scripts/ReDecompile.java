// ReDecompile.java <function name or 0xADDRESS> - print Ghidra's decompiler output (C-like pseudocode) for one function.
import ghidra.app.script.GhidraScript;
import ghidra.app.decompiler.*;
import ghidra.program.model.listing.*;
import ghidra.program.model.address.*;

public class ReDecompile extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        if (a.length < 1) { println("usage: Decompile <name|0xaddress>"); return; }
        Function f = null;
        if (a[0].startsWith("0x")) {
            f = getFunctionAt(toAddr(Long.decode(a[0])));
        } else {
            for (Function g : currentProgram.getFunctionManager().getFunctions(true)) {
                if (g.getName().equals(a[0])) { f = g; break; }
            }
        }
        if (f == null) { println("no such function: " + a[0]); return; }
        DecompInterface d = new DecompInterface();
        d.openProgram(currentProgram);
        DecompileResults r = d.decompileFunction(f, 60, monitor);
        if (!r.decompileCompleted()) { println("decompilation failed: " + r.getErrorMessage()); return; }
        println(r.getDecompiledFunction().getC());
    }
}
