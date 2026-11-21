// ReReport.java - the investigation as text: every function with its signature and comments. Write it down before you forget it.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.*;
import ghidra.program.model.symbol.SourceType;

public class ReReport extends GhidraScript {
    @Override
    public void run() throws Exception {
        for (Function f : currentProgram.getFunctionManager().getFunctions(true)) {
            if (f.isExternal() || f.getBody().getNumAddresses() < 6) continue;
            println(String.format("%s %s", f.getEntryPoint(), f.getPrototypeString(false, false)));
            String c = getPlateComment(f.getEntryPoint());
            if (c != null) println("    plate: " + c);
            Instruction i = getInstructionAt(f.getEntryPoint());
            while (i != null && f.getBody().contains(i.getAddress())) {
                String e = i.getComment(CodeUnit.EOL_COMMENT);
                if (e != null) println("    " + i.getAddress() + ": " + e);
                i = i.getNext();
            }
        }
    }
}
