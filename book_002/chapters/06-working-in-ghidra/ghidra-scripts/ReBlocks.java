// ReBlocks.java FUNCTION - the basic blocks of a function and the edges between them: the text form of Ghidra's Function Graph.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.block.*;
import ghidra.program.model.listing.*;

public class ReBlocks extends GhidraScript {
    @Override
    public void run() throws Exception {
        String name = getScriptArgs()[0];
        Function f = null;
        for (Function g : currentProgram.getFunctionManager().getFunctions(true))
            if (g.getName().equals(name)) f = g;
        if (f == null) { println("no function " + name); return; }
        SimpleBlockModel m = new SimpleBlockModel(currentProgram);
        CodeBlockIterator it = m.getCodeBlocksContaining(f.getBody(), monitor);
        java.util.List<String> out = new java.util.ArrayList<>();
        int n = 0;
        while (it.hasNext()) {
            CodeBlock b = it.next();
            n++;
            StringBuilder sb = new StringBuilder(String.format("block %s-%s ->", b.getFirstStartAddress(), b.getMaxAddress()));
            CodeBlockReferenceIterator d = b.getDestinations(monitor);
            java.util.List<String> es = new java.util.ArrayList<>();
            while (d.hasNext()) {
                CodeBlockReference r = d.next();
                es.add(r.getDestinationAddress() + " (" + r.getFlowType() + ")");
            }
            java.util.Collections.sort(es);
            for (String e : es) sb.append(" ").append(e);
            out.add(sb.toString());
        }
        java.util.Collections.sort(out);
        println(n + " basic blocks in " + name);
        for (String s : out) println(s);
    }
}
