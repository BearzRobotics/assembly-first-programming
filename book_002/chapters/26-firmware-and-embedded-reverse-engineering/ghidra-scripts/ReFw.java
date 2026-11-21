// ReFw.java MODE [ENTRY ...] - for raw firmware, where Ghidra cannot know where code starts.
//   Each ENTRY (0xADDRESS or 0xADDRESS:name) is disassembled and made a function; then every function is listed (MODE functions),
//   every string (MODE strings), or one function is decompiled (MODE decompile:NAME).  Written for Book 2, Chapter 26.
import ghidra.app.script.GhidraScript;
import ghidra.app.decompiler.*;
import ghidra.program.model.listing.*;
import ghidra.program.model.address.*;
import ghidra.program.model.symbol.SourceType;

public class ReFw extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        String mode = a[0];
        for (int i = 1; i < a.length; i++) {
            String[] p = a[i].split(":");
            Address ad = toAddr(Long.decode(p[0]));
            disassemble(ad);
            Function f = getFunctionAt(ad);
            if (f == null) f = createFunction(ad, p.length > 1 ? p[1] : null);
            if (f != null && p.length > 1) f.setName(p[1], SourceType.USER_DEFINED);
        }
        if (a.length > 1) analyzeChanges(currentProgram);
        if (mode.equals("functions")) {
            for (Function f : currentProgram.getFunctionManager().getFunctions(true))
                println(String.format("%s %5d %s", f.getEntryPoint(), f.getBody().getNumAddresses(), f.getName()));
        } else if (mode.equals("strings")) {
            for (Data d : currentProgram.getListing().getDefinedData(true))
                if (d.hasStringValue()) println(d.getAddress() + " " + d.getValue());
        } else if (mode.startsWith("decompile:")) {
            String n = mode.substring(10);
            Function f = null;
            for (Function g : currentProgram.getFunctionManager().getFunctions(true)) if (g.getName().equals(n)) f = g;
            if (f == null) { println("no such function: " + n); return; }
            DecompInterface d = new DecompInterface();
            d.openProgram(currentProgram);
            DecompileResults r = d.decompileFunction(f, 60, monitor);
            println(r.decompileCompleted() ? r.getDecompiledFunction().getC() : "decompilation failed");
        } else if (mode.equals("language")) {
            println(currentProgram.getLanguageID() + " " + currentProgram.getImageBase());
        }
    }
}
