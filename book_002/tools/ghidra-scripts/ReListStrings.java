// ReListStrings.java - print every defined string: address and text.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.*;

public class ReListStrings extends GhidraScript {
    @Override
    public void run() throws Exception {
        for (Data d : currentProgram.getListing().getDefinedData(true)) {
            if (d.hasStringValue()) println(d.getAddress() + " " + d.getValue());
        }
    }
}
