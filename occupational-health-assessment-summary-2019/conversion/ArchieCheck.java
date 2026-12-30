import com.nedap.archie.adl14.*;
import com.nedap.archie.adlparser.ADLParser;
import com.nedap.archie.aom.Archetype;
import com.nedap.archie.aom.profile.AomProfiles;
import com.nedap.archie.archetypevalidator.*;
import com.nedap.archie.rminfo.*;
import com.nedap.archie.serializer.adl.ADLArchetypeSerializer;
import org.openehr.bmm.v2.persistence.PBmmSchema;
import org.openehr.bmm.v2.persistence.odin.BmmOdinParser;
import org.openehr.bmm.v2.validation.*;
import java.nio.file.*;
import java.util.*;

/** Checks an archetype with Archie (com.nedap.healthcare.archie:archie-all 4.1.0) against the BMM schemas and
 *  AOM profiles in two folders, and writes its operational template in JSON when -DoptJson=FILE is given.
 *  adl14 converts an ADL 1.4 archetype to ADL 2 first (with -DrmRelease for the release of the model).
 *  The class path needs the jars of Archie 4.1.0 and of its dependencies, as Maven resolves them for
 *  com.nedap.healthcare.archie:archie-all:4.1.0 (that artifact itself holds only a manifest), and an SLF4J binding.
 *  Usage: java -cp JARS:. ArchieCheck adl2|adl14 BMM_DIR PROFILE_DIR ARCHETYPE [OUT.adls]  (on Windows: JARS;.)
 *  The exit code is 1 when the archetype does not parse or is not valid. */
public class ArchieCheck {
  public static void main(String[] a) throws Exception {
    String mode = a[0];
    BmmRepository repo = new BmmRepository();
    try (DirectoryStream<Path> ds = Files.newDirectoryStream(Paths.get(a[1]), "*.bmm")) {
      for (Path p : ds) {
        PBmmSchema s = BmmOdinParser.convert(Files.readString(p));
        repo.addPersistentSchema(s);
      }
    }
    new BmmSchemaConverter(repo).validateAndConvertRepository();
    for (BmmValidationResult r : repo.getModels()) {
      System.out.println("BMM " + r.getSchemaId() + " passes=" + r.passes());
      String log = r.getLogger().toString();
      if (!log.isBlank()) System.out.println("  " + log.replace("\n", "\n  "));
    }
    AomProfiles profiles = new AomProfiles();
    try (DirectoryStream<Path> ds = Files.newDirectoryStream(Paths.get(a[2]), "*.arp")) {
      for (Path p : ds) { profiles.add(Files.readString(p)); System.out.println("profile " + p.getFileName()); }
    }
    MetaModelProvider mm = new SimpleMetaModelProvider(new ReferenceModels(), repo, profiles);
    String text = Files.readString(Paths.get(a[3]));
    if (text.startsWith("\uFEFF")) text = text.substring(1);
    Archetype arch;
    if (mode.equals("adl14")) {
      ADL14ConversionConfiguration conf = new ADL14ConversionConfiguration(); if (System.getProperty("rmRelease") != null) conf.setRmRelease(System.getProperty("rmRelease"));
      ADL14Parser p14 = new ADL14Parser(mm);
      Archetype a14 = p14.parse(text, conf);
      System.out.println("ADL1.4 parse errors: " + p14.getErrors());
      ADL2ConversionResultList res = new ADL14Converter(mm, conf).convert(List.of(a14));
      ADL2ConversionResult r = res.getConversionResults().get(0);
      if (r.getException() != null) { r.getException().printStackTrace(); }
      System.out.println("conversion log: " + r.getLog());
      arch = r.getArchetype();
      if (a.length > 4) Files.writeString(Paths.get(a[4]), ADLArchetypeSerializer.serialize(arch));
    } else {
      ADLParser p = new ADLParser(mm);
      arch = p.parse(text);
      System.out.println("ADL2 parse errors: " + p.getErrors());
      if (p.getErrors().hasErrors()) System.exit(1);
    }
    ValidationResult vr = new ArchetypeValidator(mm).validate(arch);
    System.out.println("VALIDATION passes=" + vr.passes() + " messages=" + vr.getErrors().size());
    for (ValidationMessage m : vr.getErrors()) System.out.println("  " + (m.isWarning() ? "WARN " : "ERROR ") + m.getType() + " " + m.getPathInArchetype() + " : " + m.getMessage());
    if (!vr.passes()) System.exit(1);
    String optOut = System.getProperty("optJson");
    if (optOut != null) {
      com.nedap.archie.flattener.InMemoryFullArchetypeRepository r = new com.nedap.archie.flattener.InMemoryFullArchetypeRepository();
      r.addArchetype(arch);
      Archetype opt = new com.nedap.archie.flattener.Flattener(r, mm, com.nedap.archie.flattener.FlattenerConfiguration.forOperationalTemplate()).flatten(arch);
      Files.writeString(Paths.get(optOut), com.nedap.archie.json.JacksonUtil.getObjectMapper().writer().without(com.fasterxml.jackson.databind.SerializationFeature.INDENT_OUTPUT).writeValueAsString(opt));
      System.out.println("OPT written: " + optOut + " (" + opt.getClass().getSimpleName() + ")");
    }
  }
}
