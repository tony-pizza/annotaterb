# frozen_string_literal: true

module AnnotateRb
  module ModelAnnotator
    module SchemaFile
      # Top-level result of parsing a schema file. Holds the migration version and all table schemas.
      class SchemaDefinition
        attr_reader :version, :tables

        def initialize(version:, tables:)
          @version = version
          @tables = tables
        end

        def table(table_name)
          tables[table_name.to_s]
        end

        def table_exists?(table_name)
          tables.key?(table_name.to_s)
        end
      end
    end
  end
end
