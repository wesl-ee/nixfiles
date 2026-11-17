# darktable, set up to file raws the way the Lightroom import did - divinity only.
#
# Lightroom put the T2i's raws in /mnt/my-cloud/img/dcim/raw/YYYY-MM/ named
# 20260319-170953-Canon EOS REBEL T2i-EF70-300mm f-4-5.6 IS USM.CR2, and its
# JPEG exports beside them in dcim/YYYY-MM/. darktable's copy & import comes
# close: it spells the camera "EOS Rebel T2i" and the lens "Canon EF
# 70-300mm f/4-5.6 IS USM", and a variable takes one substitution, spent
# turning the lens's "/" (which would make a directory) into "-".
#
# darktable rewrites darktablerc on every exit, so it can't be a store link:
# activation sets these keys in place and leaves the rest of the file alone.
# The library stays in ~/.config/darktable; SQLite and NFS don't mix.
#
# Exports carry their time zone: a private tag timezone|+09:00 on the image
# becomes Exif OffsetTime*, and darktable-timezone.lua tags every import that
# has none with US Eastern for its date. A key present but empty in
# metadata_flags means no metadata at all, hence the explicit 2f (darktable's
# default: exif, metadata, geo tags, tags, history).
{ config, lib, pkgs, ... }:
let
  rc = pkgs.writeText "darktablerc-seed" (lib.concatStrings (lib.mapAttrsToList (k: v: "${k}=${v}\n") ({
    "session/base_directory_pattern" = "/mnt/my-cloud/img/dcim/raw";
    "session/sub_directory_pattern" = "$(EXIF.YEAR)-$(EXIF.MONTH)";
    "session/filename_pattern" = "$(EXIF.YEAR)$(EXIF.MONTH)$(EXIF.DAY)-$(EXIF.HOUR)$(EXIF.MINUTE)$(EXIF.SECOND)-$(MAKER) $(MODEL)-$(LENS//\\//-).$(FILE.EXTENSION)";
    "session/use_filename" = "false";
    "ui_last/import_last_directory" = "/mnt/sdcard/DCIM";
    "ui_last/import_recursive" = "true";
    "plugins/darkroom/workflow" = "scene-referred (sigmoid)";
    "plugins/lighttable/export/storage_name" = "disk";
    "plugins/lighttable/export/format_name" = "jpeg";
    "plugins/imageio/storage/disk/file_directory" = "/mnt/my-cloud/img/dcim/$(EXIF.YEAR)-$(EXIF.MONTH)/$(FILE.NAME)";
    "plugins/imageio/format/jpeg/quality" = "92";
    "plugins/lighttable/export/metadata_flags" = "2f";
  } // lib.listToAttrs (lib.imap0 (i: k: lib.nameValuePair "plugins/lighttable/export/metadata_formula${toString i}"
    "Exif.Photo.${k};$(CATEGORY0(timezone))") [ "OffsetTimeOriginal" "OffsetTimeDigitized" "OffsetTime" ]))));

  zones = ''
    insert or ignore into tags (name, flags) values
      ('timezone|-05:00', 2), ('timezone|-04:00', 2), ('timezone|+09:00', 2);
    update tags set flags = flags | 2 where name like 'timezone|%';
  '';

  # The T2i has an AA filter: the built-in "sharpen demosaicing | AA filter"
  # copied as a user preset that applies itself to every raw (format 2).
  sharpen = ''
    insert or ignore into presets (name, description, operation, op_version, op_params, enabled,
      blendop_params, blendop_version, multi_priority, multi_name, multi_name_hand_edited,
      model, maker, lens, iso_min, iso_max, exposure_min, exposure_max, aperture_min, aperture_max,
      focal_length_min, focal_length_max, writeprotect, autoapply, filter, def, format)
    select 'sharpen for the T2i', 'demosaicing sharpening, for a sensor behind an AA filter',
      operation, op_version, op_params, enabled, blendop_params, blendop_version, multi_priority,
      multi_name, multi_name_hand_edited, '%', '%', '%', iso_min, iso_max, exposure_min, exposure_max,
      aperture_min, aperture_max, focal_length_min, focal_length_max, 0, 1, 0, 0, 2
    from presets where operation = 'diffuse' and name = '_builtin_sharpen demosaicing | AA filter';
  '';
in
{
  home.packages = [ pkgs.darktable ];

  xdg.configFile = {
    "darktable/luarc" = { text = "require \"timezone\"\n"; force = true; };
    "darktable/lua/timezone.lua" = { source = ./darktable-timezone.lua; force = true; };
  };

  home.activation.darktable = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    dt=${config.xdg.configHome}/darktable
    run mkdir -p "$dt"
    run touch "$dt/darktablerc"
    # seed keys win; anything else darktable wrote stays
    ${pkgs.gawk}/bin/awk -F= 'NR == FNR { k = $1; sub(/^[^=]*=/, ""); v[k] = $0; next }
      $1 in v { print $1 "=" v[$1]; delete v[$1]; next } { print }
      END { for (k in v) print k "=" v[k] }' ${rc} "$dt/darktablerc" > "$dt/darktablerc.new"
    run mv "$dt/darktablerc.new" "$dt/darktablerc"
    # the built-ins exist once darktable has run; until then this waits a switch
    if [ -f "$dt/data.db" ]; then
      run ${pkgs.sqlite}/bin/sqlite3 "$dt/data.db" ${lib.escapeShellArg (sharpen + zones)}
    fi
  '';
}
