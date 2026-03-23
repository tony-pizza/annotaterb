# frozen_string_literal: true

module AnnotateRb
  module ModelAnnotator
    module SchemaFile
      # Holds all schema information for a single table, parsed from a schema file.
      class TableSchema
        attr_reader :name, :primary_key, :comment, :columns, :indexes, :foreign_keys,
          :check_constraints

        def initialize(name:, columns:, primary_key: "id", comment: nil, indexes: [],
          foreign_keys: [], check_constraints: [])
          @name = name.to_s
          @primary_key = primary_key
          @comment = comment
          @columns = columns
          @indexes = indexes
          @foreign_keys = foreign_keys
          @check_constraints = check_constraints
        end

        def column_defaults
          @column_defaults ||= columns.each_with_object({}) do |col, h|
            h[col.name] = col.default
          end
        end
      end
    end
  end
end
