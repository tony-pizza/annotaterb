# frozen_string_literal: true

module AnnotateRb
  module ModelAnnotator
    module SchemaFile
      autoload :ColumnInfo, "annotate_rb/model_annotator/schema_file/column_info"
      autoload :IndexInfo, "annotate_rb/model_annotator/schema_file/index_info"
      autoload :ForeignKeyInfo, "annotate_rb/model_annotator/schema_file/foreign_key_info"
      autoload :CheckConstraintInfo, "annotate_rb/model_annotator/schema_file/check_constraint_info"
      autoload :TableSchema, "annotate_rb/model_annotator/schema_file/table_schema"
      autoload :SchemaDefinition, "annotate_rb/model_annotator/schema_file/schema_definition"
      autoload :SchemaParser, "annotate_rb/model_annotator/schema_file/schema_parser"
    end
  end
end
