# frozen_string_literal: true

module AnnotateRb
  module ModelAnnotator
    module SchemaFile
      # Duck-types ActiveRecord::ConnectionAdapters::CheckConstraintDefinition.
      class CheckConstraintInfo
        attr_reader :name, :expression

        def initialize(name:, expression:, validated: true)
          @name = name&.to_s
          @expression = expression
          @validated = validated
        end

        def validated?
          @validated
        end
      end
    end
  end
end
