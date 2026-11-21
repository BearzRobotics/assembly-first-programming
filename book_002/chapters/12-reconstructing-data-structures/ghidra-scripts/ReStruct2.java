// ReStruct2.java NAME SIZE "off:type:name:count ..."   - define a structure (or, with SIZE = union, a union) in the program's data type manager.
//   types: uint int ushort short uchar char byte long ulong double float ptr (pointer to void), ptr:NAME (pointer to the type NAME, a
//          scalar from the list above or a defined type; NAME may be the structure being defined), pp:NAME (pointer to pointer to NAME),
//          struct:NAME (an existing structure or union embedded by value).
//   count is the array length (1 for a plain field). For a union, "off" is ignored (every arm starts at 0).
//   example: ReStruct2.java node_t 16 "0:int:value:1 8:ptr:node_t:next:1"   (for ptr:TARGET and struct:NAME the fields are off:ptr:TARGET:field:count,
//            five parts; every other type has four: off:type:field:count)
// Chapter 6's ReStruct.java does the same for integer fields only; this one adds the types a data structure needs.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.data.*;

public class ReStruct2 extends GhidraScript {
    DataType scalar(String t) {
        switch (t) {
            case "uint": return UnsignedIntegerDataType.dataType;
            case "int": return IntegerDataType.dataType;
            case "ushort": return UnsignedShortDataType.dataType;
            case "short": return ShortDataType.dataType;
            case "uchar": return UnsignedCharDataType.dataType;
            case "char": return CharDataType.dataType;
            case "byte": return ByteDataType.dataType;
            case "long": return LongLongDataType.dataType;
            case "ulong": return UnsignedLongLongDataType.dataType;
            case "double": return DoubleDataType.dataType;
            case "float": return FloatDataType.dataType;
            case "ptr": return PointerDataType.dataType;
        }
        throw new IllegalArgumentException("unknown type " + t);
    }

    boolean isScalar(String t) {
        try { scalar(t); return true; } catch (IllegalArgumentException e) { return false; }
    }

    DataType named(String name) {
        DataType d = currentProgram.getDataTypeManager().getDataType("/" + name);
        if (d == null) throw new IllegalArgumentException("no such type: " + name);
        return d;
    }

    @Override
    public void run() throws Exception {
        String[] a = getScriptArgs();
        String name = a[0];
        boolean union = a[1].equals("union");
        Composite c = union ? new UnionDataType(name) : new StructureDataType(name, Integer.parseInt(a[1]));
        for (String f : a[2].trim().split("\\s+")) {
            String[] p = f.split(":");
            int off = Integer.parseInt(p[0]);
            String type = p[1], field;
            int count;
            DataType dt;
            if ((type.equals("ptr") || type.equals("pp")) && p.length == 5) {   // off:ptr:TARGET:field:count
                String target = p[2];
                field = p[3]; count = Integer.parseInt(p[4]);
                DataType t = target.equals(name) ? c : isScalar(target) ? scalar(target) : named(target);
                dt = new PointerDataType(t);
                if (type.equals("pp")) dt = new PointerDataType(dt);
            } else if (type.equals("struct")) {                    // off:struct:NAME:field:count
                field = p[3]; count = Integer.parseInt(p[4]);
                dt = named(p[2]);
            } else {                                               // off:type:field:count
                field = p[2]; count = Integer.parseInt(p[3]);
                dt = scalar(type);
            }
            if (count > 1) dt = new ArrayDataType(dt, count, dt.getLength());
            if (union) c.add(dt, field, null);
            else ((Structure) c).replaceAtOffset(off, dt, dt.getLength(), field, null);
        }
        int tx = currentProgram.startTransaction("ReStruct2");
        currentProgram.getDataTypeManager().addDataType(c, DataTypeConflictHandler.REPLACE_HANDLER);
        currentProgram.endTransaction(tx, true);
        println("defined " + (union ? "union " : "struct ") + name + ", " + c.getLength() + " bytes, " + c.getNumDefinedComponents() + " fields");
    }
}
