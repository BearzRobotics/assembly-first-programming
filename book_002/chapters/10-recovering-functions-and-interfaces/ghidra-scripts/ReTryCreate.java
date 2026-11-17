// ReTryCreate.java ADDRESS [LINES] - in memory only: create a function at ADDRESS (a callback that nothing calls, so
// auto-analysis missed it), then print the decompiler's first lines for it.
import ghidra.app.script.GhidraScript;
import ghidra.app.decompiler.*;
import ghidra.program.model.listing.*;

public class ReTryCreate extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        int lines = a.length > 1 ? Integer.parseInt(a[1]) : 12;
        Function f = getFunctionAt(toAddr(a[0]));
        String had = f != null ? "already a function" : "no function yet";
        if (f == null) {
            disassemble(toAddr(a[0]));
            f = createFunction(toAddr(a[0]), null);
        }
        if (f == null) { println("could not create a function at " + a[0]); return; }
        println(a[0] + ": " + had + (had.startsWith("no") ? "; created, " + f.getBody().getNumAddresses() + " bytes" : ""));
        DecompInterface d = new DecompInterface();
        d.openProgram(currentProgram);
        DecompileResults r = d.decompileFunction(f, 60, monitor);
        if (!r.decompileCompleted()) { println("decompilation failed: " + r.getErrorMessage()); return; }
        String[] c = r.getDecompiledFunction().getC().split("\n");
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < Math.min(lines, c.length); i++) sb.append(c[i]).append("\n");
        println(sb.toString().trim());
    }
}
