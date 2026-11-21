// ReProgramInfo.java - what the importer decided: format, processor and compiler, image base, entry points, memory blocks.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.mem.*;
import ghidra.program.model.address.*;

public class ReProgramInfo extends GhidraScript {
    @Override
    public void run() throws Exception {
        println("format:   " + currentProgram.getExecutableFormat());
        println("language: " + currentProgram.getLanguageID());
        println("compiler: " + currentProgram.getCompilerSpec().getCompilerSpecID());
        println("base:     " + currentProgram.getImageBase());
        println("endian:   " + (currentProgram.getLanguage().isBigEndian() ? "big" : "little"));
        int n = 0;
        for (ghidra.program.model.listing.Function f : currentProgram.getFunctionManager().getFunctions(true)) n++;
        println("functions: " + n);
        for (MemoryBlock b : currentProgram.getMemory().getBlocks()) {
            println(String.format("block %-10s %s-%s %s%s%s%s", b.getName(), b.getStart(), b.getEnd(),
                    b.isRead() ? "r" : "-", b.isWrite() ? "w" : "-", b.isExecute() ? "x" : "-", b.isInitialized() ? "" : " (uninitialized)"));
        }
    }
}
