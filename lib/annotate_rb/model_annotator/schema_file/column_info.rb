# frozen_string_literal: true

module AnnotateRb
  module ModelAnnotator
    module SchemaFile
      # Duck-types ActiveRecord::ConnectionAdapters::Column for use when reading schema from a file.
      class ColumnInfo
        attr_reader :name, :type, :null, :default, :limit, :precision, :scale, :comment,
          :array, :default_function

        def initialize(name, type, null: true, default: nil, limit: nil, precision: nil,
          scale: nil, comment: nil, array: false, default_function: nil,
          virtual: false, primary_key: false)
          @name = name.to_s
          @type = type
          @null = null
          @default = default
          @limit = limit
          @precision = precision
          @scale = scale
          @comment = comment
          @array = array
          @default_function = default_function
          @virtual = virtual
          @primary_key = primary_key
        end

        def sql_type
          @sql_type ||= type.to_s
        end

        def bigint?
          type == :bigint
        end

        def unsigned?
          false
        end

        def virtual?
          @virtual
        end

        def primary_key?
          @primary_key
        end
      end
    end
  end
end
