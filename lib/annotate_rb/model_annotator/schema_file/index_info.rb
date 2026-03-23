# frozen_string_literal: true

module AnnotateRb
  module ModelAnnotator
    module SchemaFile
      # Duck-types ActiveRecord::ConnectionAdapters::IndexDefinition.
      class IndexInfo
        attr_reader :name, :columns, :unique, :where, :using, :include, :comment, :orders,
          :nulls_not_distinct

        def initialize(name:, columns:, unique: false, where: nil, using: nil, include: nil,
          comment: nil, orders: nil, nulls_not_distinct: nil)
          @name = name.to_s
          @columns = Array(columns).map(&:to_s)
          @unique = unique
          @where = where
          @using = using&.to_sym
          @include = include
          @comment = comment
          @orders = orders
          @nulls_not_distinct = nulls_not_distinct
        end
      end
    end
  end
end
