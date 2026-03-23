# frozen_string_literal: true

module AnnotateRb
  module ModelAnnotator
    module SchemaFile
      # Duck-types ActiveRecord::ConnectionAdapters::ForeignKeyDefinition.
      class ForeignKeyInfo
        attr_reader :name, :column, :primary_key, :to_table, :on_delete, :on_update

        def initialize(to_table:, column:, name: nil, primary_key: "id", on_delete: nil, on_update: nil)
          @name = name&.to_s
          @column = column
          @primary_key = primary_key
          @to_table = to_table.to_s
          @on_delete = on_delete&.to_sym
          @on_update = on_update&.to_sym
        end
      end
    end
  end
end
