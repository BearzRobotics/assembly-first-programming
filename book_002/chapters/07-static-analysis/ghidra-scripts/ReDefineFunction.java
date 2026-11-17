// ReDefineFunction.java <0xADDRESS> <name> - tell Ghidra "there is a function here" (it found none by itself) and name it.
// This is a hypothesis written into the database: Ghidra disassembles from the address and builds the function body.
import ghidra.app.script.GhidraScript;
import ghidra.app.cmd.disassemble.DisassembleCommand;
import ghidra.program.model.listing.*;
import ghidra.program.model.address.*;
import ghidra.program.model.symbol.SourceType;

public class ReDefineFunction extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        Address at = toAddr(Long.decode(a[0]));
        Function f = getFunctionAt(at);
        if (f == null) {
            disassemble(at);
            f = createFunction(at, a[1]);
        } else {
            f.setName(a[1], SourceType.USER_DEFINED);
        }
        println(f == null ? "could not create a function at " + a[0] : String.format("%s %d %s", f.getEntryPoint(), f.getBody().getNumAddresses(), f.getName()));
    }
}
