export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  graphql_public: {
    Tables: {
      [_ in never]: never
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      graphql: {
        Args: {
          extensions?: Json
          operationName?: string
          query?: string
          variables?: Json
        }
        Returns: Json
      }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
  public: {
    Tables: {
      charges: {
        Row: {
          channel: string
          created_at: string
          expires_at: string
          id: string
          payment_id: string
          payout_account_id: string
          pey_id: string | null
          qr_content: string | null
        }
        ComputedFields: never
        Insert: {
          channel: string
          created_at?: string
          expires_at: string
          id?: string
          payment_id: string
          payout_account_id: string
          pey_id?: string | null
          qr_content?: string | null
        }
        Update: {
          channel?: string
          created_at?: string
          expires_at?: string
          id?: string
          payment_id?: string
          payout_account_id?: string
          pey_id?: string | null
          qr_content?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "charges_payment_id_fkey"
            columns: ["payment_id"]
            isOneToOne: false
            referencedRelation: "payments"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "charges_payout_account_id_fkey"
            columns: ["payout_account_id"]
            isOneToOne: false
            referencedRelation: "payout_accounts"
            referencedColumns: ["id"]
          },
        ]
      }
      network_invites: {
        Row: {
          created_at: string
          created_by: string
          expires_at: string
          network_id: string
          token: string
          uses_left: number
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          created_by: string
          expires_at?: string
          network_id: string
          token?: string
          uses_left?: number
        }
        Update: {
          created_at?: string
          created_by?: string
          expires_at?: string
          network_id?: string
          token?: string
          uses_left?: number
        }
        Relationships: [
          {
            foreignKeyName: "network_invites_created_by_fkey"
            columns: ["created_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "network_invites_network_id_fkey"
            columns: ["network_id"]
            isOneToOne: false
            referencedRelation: "networks"
            referencedColumns: ["id"]
          },
        ]
      }
      network_members: {
        Row: {
          invited_by: string | null
          joined_at: string
          network_id: string
          profile_id: string
        }
        ComputedFields: never
        Insert: {
          invited_by?: string | null
          joined_at?: string
          network_id: string
          profile_id: string
        }
        Update: {
          invited_by?: string | null
          joined_at?: string
          network_id?: string
          profile_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "network_members_invited_by_fkey"
            columns: ["invited_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "network_members_network_id_fkey"
            columns: ["network_id"]
            isOneToOne: false
            referencedRelation: "networks"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "network_members_profile_id_fkey"
            columns: ["profile_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      networks: {
        Row: {
          created_at: string
          id: string
          name: string
          owner_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          name: string
          owner_id: string
        }
        Update: {
          created_at?: string
          id?: string
          name?: string
          owner_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "networks_owner_id_fkey"
            columns: ["owner_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      payments: {
        Row: {
          amount_cents: number
          created_at: string
          due_date: string | null
          folio: number
          id: string
          kind: string
          paid_at: string | null
          payee_id: string
          payer_id: string
          round: number | null
          status: string
          tanda_id: string
        }
        ComputedFields: never
        Insert: {
          amount_cents: number
          created_at?: string
          due_date?: string | null
          folio?: never
          id?: string
          kind?: string
          paid_at?: string | null
          payee_id: string
          payer_id: string
          round?: number | null
          status?: string
          tanda_id: string
        }
        Update: {
          amount_cents?: number
          created_at?: string
          due_date?: string | null
          folio?: never
          id?: string
          kind?: string
          paid_at?: string | null
          payee_id?: string
          payer_id?: string
          round?: number | null
          status?: string
          tanda_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "payments_payee_id_fkey"
            columns: ["payee_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "payments_payer_id_fkey"
            columns: ["payer_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "payments_tanda_id_fkey"
            columns: ["tanda_id"]
            isOneToOne: false
            referencedRelation: "tandas"
            referencedColumns: ["id"]
          },
        ]
      }
      payout_accounts: {
        Row: {
          bank: string | null
          clabe_last4: string
          created_at: string
          error: string | null
          holder_name: string
          id: string
          pey_id: string | null
          profile_id: string
          status: string
          terms_accepted_at: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          bank?: string | null
          clabe_last4: string
          created_at?: string
          error?: string | null
          holder_name: string
          id?: string
          pey_id?: string | null
          profile_id: string
          status?: string
          terms_accepted_at?: string
          updated_at?: string
        }
        Update: {
          bank?: string | null
          clabe_last4?: string
          created_at?: string
          error?: string | null
          holder_name?: string
          id?: string
          pey_id?: string | null
          profile_id?: string
          status?: string
          terms_accepted_at?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "payout_accounts_profile_id_fkey"
            columns: ["profile_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      phone_codes: {
        Row: {
          attempts: number
          code_hash: string
          expires_at: string
          last_sent_at: string
          phone: string
          profile_id: string
          sent_in_window: number
          window_start: string
        }
        ComputedFields: never
        Insert: {
          attempts?: number
          code_hash: string
          expires_at: string
          last_sent_at?: string
          phone: string
          profile_id: string
          sent_in_window?: number
          window_start?: string
        }
        Update: {
          attempts?: number
          code_hash?: string
          expires_at?: string
          last_sent_at?: string
          phone?: string
          profile_id?: string
          sent_in_window?: number
          window_start?: string
        }
        Relationships: [
          {
            foreignKeyName: "phone_codes_profile_id_fkey"
            columns: ["profile_id"]
            isOneToOne: true
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          created_at: string
          full_name: string
          id: string
          phone: string
          phone_verified_at: string | null
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          full_name: string
          id: string
          phone: string
          phone_verified_at?: string | null
        }
        Update: {
          created_at?: string
          full_name?: string
          id?: string
          phone?: string
          phone_verified_at?: string | null
        }
        Relationships: []
      }
      reminders: {
        Row: {
          attempts: number
          claimed_at: string
          id: string
          kind: string
          profile_id: string
          sent_at: string | null
          subject: string
        }
        ComputedFields: never
        Insert: {
          attempts?: number
          claimed_at?: string
          id?: string
          kind: string
          profile_id: string
          sent_at?: string | null
          subject: string
        }
        Update: {
          attempts?: number
          claimed_at?: string
          id?: string
          kind?: string
          profile_id?: string
          sent_at?: string | null
          subject?: string
        }
        Relationships: [
          {
            foreignKeyName: "reminders_profile_id_fkey"
            columns: ["profile_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      tanda_members: {
        Row: {
          defaulted_at: string | null
          position: number | null
          profile_id: string
          status: string
          tanda_id: string
          terms_accepted_at: string
        }
        ComputedFields: never
        Insert: {
          defaulted_at?: string | null
          position?: number | null
          profile_id: string
          status?: string
          tanda_id: string
          terms_accepted_at?: string
        }
        Update: {
          defaulted_at?: string | null
          position?: number | null
          profile_id?: string
          status?: string
          tanda_id?: string
          terms_accepted_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "tanda_members_profile_id_fkey"
            columns: ["profile_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "tanda_members_tanda_id_fkey"
            columns: ["tanda_id"]
            isOneToOne: false
            referencedRelation: "tandas"
            referencedColumns: ["id"]
          },
        ]
      }
      tandas: {
        Row: {
          contribution_cents: number
          created_at: string
          frequency: string
          grace_days: number
          id: string
          name: string
          network_id: string
          organizer_id: string
          size: number
          start_date: string
          status: string
        }
        ComputedFields: never
        Insert: {
          contribution_cents: number
          created_at?: string
          frequency: string
          grace_days?: number
          id?: string
          name: string
          network_id: string
          organizer_id: string
          size: number
          start_date: string
          status?: string
        }
        Update: {
          contribution_cents?: number
          created_at?: string
          frequency?: string
          grace_days?: number
          id?: string
          name?: string
          network_id?: string
          organizer_id?: string
          size?: number
          start_date?: string
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "tandas_network_id_fkey"
            columns: ["network_id"]
            isOneToOne: false
            referencedRelation: "networks"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "tandas_organizer_id_fkey"
            columns: ["organizer_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      transfers: {
        Row: {
          amount_cents: number
          charge_id: string
          created_at: string
          surplus: boolean
          transaction_id: string
        }
        ComputedFields: never
        Insert: {
          amount_cents: number
          charge_id: string
          created_at?: string
          surplus?: boolean
          transaction_id: string
        }
        Update: {
          amount_cents?: number
          charge_id?: string
          created_at?: string
          surplus?: boolean
          transaction_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "transfers_charge_id_fkey"
            columns: ["charge_id"]
            isOneToOne: false
            referencedRelation: "charges"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      accept_invite: { Args: { p_token: string }; Returns: string }
      assert_can_join: {
        Args: {
          p_contribution_cents: number
          p_profile: string
          p_tanda: string
        }
        Returns: undefined
      }
      claim_reminders: {
        Args: { p_secret: string; p_tanda?: string; p_today?: string }
        Returns: {
          amount_cents: number
          due_date: string
          full_name: string
          id: string
          kind: string
          last_date: string
          other_name: string
          payment_id: string
          phone: string
          tanda_id: string
          tanda_name: string
        }[]
      }
      complete_if_done: { Args: { p_tanda: string }; Returns: undefined }
      configure_reminders: {
        Args: { p_functions_url: string }
        Returns: undefined
      }
      confirm_phone_code: {
        Args: { p_hash: string; p_profile: string }
        Returns: string
      }
      create_invite: { Args: { p_network: string }; Returns: string }
      create_network: { Args: { p_name: string }; Returns: string }
      create_tanda: {
        Args: {
          p_accept_terms: boolean
          p_contribution_cents: number
          p_frequency: string
          p_grace_days?: number
          p_name: string
          p_network: string
          p_size: number
          p_start_date: string
        }
        Returns: string
      }
      invite_info: {
        Args: { p_token: string }
        Returns: {
          invited_by: string
          is_valid: boolean
          members: number
          network_name: string
        }[]
      }
      is_network_member: { Args: { p_network: string }; Returns: boolean }
      is_on_hold: {
        Args: { p_profile: string; p_tanda: string }
        Returns: boolean
      }
      is_tanda_member: { Args: { p_tanda: string }; Returns: boolean }
      issue_phone_code: {
        Args: { p_hash: string; p_profile: string }
        Returns: string
      }
      join_tanda: {
        Args: { p_accept_terms: boolean; p_tanda: string }
        Returns: undefined
      }
      leave_tanda: { Args: { p_tanda: string }; Returns: undefined }
      mx_today: { Args: Record<PropertyKey, never>; Returns: string }
      my_profile: {
        Args: Record<PropertyKey, never>
        Returns: {
          can_receive: boolean
          full_name: string
          id: string
          phone: string
          phone_verified: boolean
        }[]
      }
      network_ratings: {
        Args: { p_network: string }
        Returns: {
          completed: number
          defaults: number
          full_name: string
          level: number
          max_contribution_cents: number
          open_debt_cents: number
          paid_late: number
          paid_on_time: number
          profile_id: string
        }[]
      }
      pending_reminders: {
        Args: { p_tanda?: string; p_today?: string }
        Returns: {
          amount_cents: number
          due_date: string
          kind: string
          last_date: string
          other_name: string
          payment_id: string
          profile_id: string
          subject: string
          tanda_id: string
          tanda_name: string
        }[]
      }
      prepare_charge: {
        Args: { p_payer: string; p_payment: string }
        Returns: {
          amount_cents: number
          folio: number
          payer_phone: string
          payment_id: string
          payout_account_id: string
          pey_account_id: string
          tanda_name: string
        }[]
      }
      rating_of: {
        Args: { p_profile: string }
        Returns: {
          completed: number
          defaults: number
          level: number
          max_contribution_cents: number
          open_debt_cents: number
          paid_late: number
          paid_on_time: number
        }[]
      }
      record_transfer: {
        Args: {
          p_amount_cents: number
          p_paid_at?: string
          p_pey_id: string
          p_transaction_id: string
        }
        Returns: string
      }
      round_date: {
        Args: { p_frequency: string; p_round: number; p_start: string }
        Returns: string
      }
      run_daily: { Args: { p_today?: string }; Returns: Json }
      save_profile: {
        Args: { p_full_name: string; p_phone: string }
        Returns: undefined
      }
      settle_default: {
        Args: { p_member: string; p_tanda: string; p_today?: string }
        Returns: number
      }
      start_tanda: { Args: { p_tanda: string }; Returns: undefined }
      tanda_dates: {
        Args: { p_frequency: string; p_size: number; p_start: string }
        Returns: {
          due_date: string
          round: number
        }[]
      }
      tanda_schedule: {
        Args: { p_size: number }
        Returns: {
          payee_position: number
          payer_position: number
          round: number
        }[]
      }
      trigger_reminders: { Args: { p_tanda?: string }; Returns: number }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  graphql_public: {
    Enums: {},
  },
  public: {
    Enums: {},
  },
} as const
