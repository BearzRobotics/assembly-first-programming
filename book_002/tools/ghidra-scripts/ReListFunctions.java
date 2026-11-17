// ReListFunctions.java - print every function Ghidra found: address, size in bytes, name (one per line, sorted by address).
// Run through book_002/tools/ghidra.sh, not directly.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.*;

public class ReListFunctions extends GhidraScript {
    @Override
    public void run() throws Exception {
        FunctionIterator it = currentProgram.getFunctionManager().getFunctions(true);
        while (it.hasNext()) {
            Function f = it.next();
            println(String.format("%s %5d %s", f.getEntryPoint(), f.getBody().getNumAddresses(), f.getName()));
        }
    }
}
