class_name SaveContext
extends RefCounted

#State of one pack or restore pass.

var mercs_by_uid: Dictionary = {}
#Object ids inside one section: instance id to number on pack, number to instance on restore.
var shared: Dictionary = {}
var problems: PackedStringArray
var version: int = SaveCodec.VERSION
