# frozen_string_literal: true

module AnnotateRb
  module ModelAnnotator
    module SchemaFile
      # Parses a Rails schema.rb file into a SchemaDefinition without requiring a database connection.
      #
      # Evaluates the schema DSL (create_table, add_foreign_key, etc.) by substituting the
      # ActiveRecord::Schema.define call with a direct call on a recording context object.
      class SchemaParser
        SCHEMA_DEFINE_PATTERN = /\bActiveRecord::Schema(\[.*?\])?\.define\(/

        class Error < StandardError; end

        def self.parse(file_path)
          new(file_path).parse
        end

        def initialize(file_path)
          @file_path = file_path
        end

        def parse
          file_path_str = @file_path.to_s
          content = File.read(@file_path)
          context = DefinitionContext.new

          # Transform `ActiveRecord::Schema[7.0].define(` → `define(` so instance_eval can route
          # the call to our context object.
          modified = content.gsub(SCHEMA_DEFINE_PATTERN, "define(")

          context.instance_eval(modified, file_path_str)
          context.to_schema_definition
        rescue SyntaxError, ScriptError => e
          raise Error, "Failed to parse schema file '#{@file_path}': #{e.message}"
        end

        # Records the top-level schema DSL (define, create_table, add_foreign_key, etc.)
        class DefinitionContext
          def initialize
            @version = 0
            @raw_tables = {}
          end

          def define(version: 0, &block)
            @version = version
            instance_eval(&block)
          end

          def create_table(table_name, **options, &block)
            table = TableDefinitionContext.new(table_name.to_s, options)
            block&.call(table)
            @raw_tables[table_name.to_s] = table
          end

          def add_foreign_key(from_table, to_table, **options)
            @raw_tables[from_table.to_s]&.add_foreign_key(to_table.to_s, options)
          end

          def add_check_constraint(table_name, expression, **options)
            @raw_tables[table_name.to_s]&.add_check_constraint(expression, options)
          end

          def add_index(table_name, columns, **options)
            @raw_tables[table_name.to_s]&.add_index(Array(columns).map(&:to_s), options)
          end

          # No-ops for extensions and raw SQL
          def enable_extension(*); end

          def execute(*); end

          def create_schema(*); end

          def create_enum(*); end

          def create_sequence(*); end

          def method_missing(name, *args, **kwargs, &block)
            # Silently ignore unknown schema DSL methods (e.g. adapter-specific helpers)
          end

          def respond_to_missing?(name, include_private = false)
            true
          end

          def to_schema_definition
            tables = @raw_tables.transform_values(&:to_table_schema)
            SchemaDefinition.new(version: @version, tables: tables)
          end
        end

        # Records column, index, FK, and check constraint definitions within a create_table block.
        class TableDefinitionContext
          COLUMN_TYPES = %i[
            string text integer bigint float decimal datetime timestamp time date binary
            boolean json jsonb uuid hstore inet cidr macaddr citext ltree tsvector
            primary_key
          ].freeze

          def initialize(table_name, options = {})
            @table_name = table_name
            @options = options
            @columns = []
            @indexes = []
            @foreign_keys = []
            @check_constraints = []

            add_implicit_primary_key unless skip_implicit_pk?
          end

          COLUMN_TYPES.each do |col_type|
            define_method(col_type) do |col_name, **opts|
              add_column(col_type, col_name.to_s, opts)
            end
          end

          def virtual(col_name, type: :string, as: nil, **opts)
            @columns << ColumnInfo.new(
              col_name.to_s,
              normalize_type(type),
              null: opts.fetch(:null, true),
              comment: opts[:comment],
              virtual: true,
              default_function: as&.to_s
            )
          end

          def timestamps(**opts)
            null = opts.fetch(:null, false)
            @columns << ColumnInfo.new("created_at", :datetime, null: null)
            @columns << ColumnInfo.new("updated_at", :datetime, null: null)
          end

          def references(ref_name, **opts)
            col_name = "#{ref_name}_id"
            col_type = normalize_type(opts.fetch(:type, :bigint))

            @columns << ColumnInfo.new(col_name, col_type, null: opts.fetch(:null, true))

            if opts[:polymorphic]
              @columns << ColumnInfo.new("#{ref_name}_type", :string, null: opts.fetch(:null, true))
            end

            if opts[:index]
              idx_opts = opts[:index].is_a?(Hash) ? opts[:index] : {}
              idx_cols = opts[:polymorphic] ? ["#{ref_name}_id", "#{ref_name}_type"] : [col_name]
              add_index(idx_cols, idx_opts)
            end
          end

          alias_method :belongs_to, :references

          def index(columns, **opts)
            add_index(Array(columns).map(&:to_s), opts)
          end

          def add_foreign_key(to_table, options)
            column = options[:column] || "#{to_table.to_s.singularize}_id"
            @foreign_keys << ForeignKeyInfo.new(
              to_table: to_table.to_s,
              column: column.to_s,
              name: options[:name]&.to_s,
              primary_key: (options[:primary_key] || "id").to_s,
              on_delete: options[:on_delete],
              on_update: options[:on_update]
            )
          end

          def add_check_constraint(expression, options)
            @check_constraints << CheckConstraintInfo.new(
              name: options[:name]&.to_s,
              expression: expression,
              validated: options.fetch(:validate, true)
            )
          end

          def add_index(columns, options)
            name = options[:name]&.to_s || default_index_name(columns)
            @indexes << IndexInfo.new(
              name: name,
              columns: columns,
              unique: options.fetch(:unique, false),
              where: options[:where],
              using: options[:using],
              include: options[:include],
              comment: options[:comment],
              orders: options[:order],
              nulls_not_distinct: options[:nulls_not_distinct]
            )
          end

          def to_table_schema
            TableSchema.new(
              name: @table_name,
              primary_key: primary_key_name,
              comment: @options[:comment],
              columns: @columns,
              indexes: @indexes,
              foreign_keys: @foreign_keys,
              check_constraints: @check_constraints
            )
          end

          private

          def skip_implicit_pk?
            @options[:id] == false
          end

          def primary_key_name
            return nil if @options[:id] == false

            pk = @options[:primary_key]
            return nil if pk.is_a?(Array) # composite PK

            (pk || "id").to_s
          end

          def add_implicit_primary_key
            pk_name = primary_key_name
            return unless pk_name

            pk_type = normalize_type(@options[:id] || :bigint)
            pk_default = @options[:default]

            @columns << ColumnInfo.new(
              pk_name,
              pk_type,
              null: false,
              default: pk_default.respond_to?(:call) ? nil : pk_default,
              primary_key: true
            )
          end

          def add_column(col_type, col_name, opts)
            norm_type = normalize_type(col_type)
            default = opts[:default]
            default = nil if default.respond_to?(:call) # lambda defaults not representable

            @columns << ColumnInfo.new(
              col_name,
              norm_type,
              null: opts.fetch(:null, true),
              default: default,
              limit: opts[:limit],
              precision: opts[:precision],
              scale: opts[:scale],
              comment: opts[:comment],
              array: opts.fetch(:array, false)
            )

            if opts[:index]
              idx_opts = opts[:index].is_a?(Hash) ? opts[:index] : {}
              add_index([col_name], idx_opts)
            end
          end

          def normalize_type(type)
            case type.to_s
            when "primary_key" then :bigint
            when "string"    then :string
            when "text"      then :text
            when "integer"   then :integer
            when "bigint"    then :bigint
            when "float"     then :float
            when "decimal"   then :decimal
            when "datetime"  then :datetime
            when "timestamp" then :timestamp
            when "time"      then :time
            when "date"      then :date
            when "binary"    then :binary
            when "boolean"   then :boolean
            when "json"      then :json
            when "jsonb"     then :jsonb
            when "uuid"      then :uuid
            when "hstore"    then :hstore
            when "inet"      then :inet
            when "cidr"      then :cidr
            when "macaddr"   then :macaddr
            when "citext"    then :citext
            when "ltree"     then :ltree
            when "tsvector"  then :tsvector
            else type.to_sym
            end
          end

          def default_index_name(columns)
            "index_#{@table_name}_on_#{columns.join("_and_")}"
          end
        end
      end
    end
  end
end
