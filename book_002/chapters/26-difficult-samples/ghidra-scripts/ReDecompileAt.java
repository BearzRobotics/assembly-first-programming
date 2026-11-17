// ReDecompileAt.java 0xADDRESS - make a function at ADDRESS if Ghidra did not find one (it often misses main in a stripped static program),
// then print the decompiler's pseudocode for it. Written for Book 2, Chapter 26.
import ghidra.app.script.GhidraScript;
import ghidra.app.decompiler.*;
import ghidra.program.model.listing.*;
import ghidra.program.model.address.*;

public class ReDecompileAt extends GhidraScript {
    @Override
    public void run() throws Exception {
        Address a = toAddr(Long.decode(getScriptArgs()[0]));
        Function f = getFunctionAt(a);
        if (f == null) { disassemble(a); f = createFunction(a, null); }
        if (f == null) { println("could not create a function at " + a); return; }
        DecompInterface d = new DecompInterface();
        d.openProgram(currentProgram);
        DecompileResults r = d.decompileFunction(f, 60, monitor);
        println(r.decompileCompleted() ? r.getDecompiledFunction().getC() : "decompilation failed");
    }
}
