// ReSignature.java ADDRESS "C DECLARATION" - set the function's return type, parameter names and types from a C declaration.
// Types come from the program's data type manager (so a structure you defined with ReStruct can be used: "account_t *").
import ghidra.app.script.GhidraScript;
import ghidra.app.cmd.function.ApplyFunctionSignatureCmd;
import ghidra.app.util.parser.FunctionSignatureParser;
import ghidra.program.model.data.*;
import ghidra.program.model.listing.*;
import ghidra.program.model.symbol.SourceType;

public class ReSignature extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        Function f = getFunctionAt(toAddr(a[0]));
        if (f == null) { println("no function at " + a[0]); return; }
        DataTypeManager dtm = currentProgram.getDataTypeManager();
        FunctionSignatureParser parser = new FunctionSignatureParser(dtm, null);
        FunctionDefinitionDataType def = parser.parse(null, a[1]);
        new ApplyFunctionSignatureCmd(f.getEntryPoint(), def, SourceType.USER_DEFINED).applyTo(currentProgram, monitor);
        // the signature has no calling convention of its own: say it is the compiler's default (System V here), or the decompiler warns
        f.setCallingConvention(currentProgram.getCompilerSpec().getDefaultCallingConvention().getName());
        println("signature: " + f.getPrototypeString(true, false));
    }
}
