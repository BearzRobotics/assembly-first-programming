// ReTrySignature.java ADDRESS "C DECLARATION" [LINES] - in memory only: create the function if there is none, apply the declaration, then print the decompiler's
// first lines for it. Nothing is saved (gh.sh runs read-only), so the experiment can be repeated with another declaration.
import ghidra.app.script.GhidraScript;
import ghidra.app.cmd.function.ApplyFunctionSignatureCmd;
import ghidra.app.decompiler.*;
import ghidra.app.util.parser.FunctionSignatureParser;
import ghidra.program.model.data.*;
import ghidra.program.model.listing.*;
import ghidra.program.model.symbol.SourceType;

public class ReTrySignature extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        Function f = getFunctionAt(toAddr(a[0]));
        if (f == null) {                                   // a callback nothing calls: auto-analysis never made a function of it
            disassemble(toAddr(a[0]));
            f = createFunction(toAddr(a[0]), null);
        }
        if (f == null) { println("no function at " + a[0]); return; }
        int lines = a.length > 2 ? Integer.parseInt(a[2]) : 12;
        if (a[1].length() > 0 && !a[1].equals("-")) {
            FunctionSignatureParser parser = new FunctionSignatureParser(currentProgram.getDataTypeManager(), null);
            FunctionDefinitionDataType def = parser.parse(null, a[1]);
            new ApplyFunctionSignatureCmd(f.getEntryPoint(), def, SourceType.USER_DEFINED).applyTo(currentProgram, monitor);
            f.setCallingConvention(currentProgram.getCompilerSpec().getDefaultCallingConvention().getName());
        }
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
